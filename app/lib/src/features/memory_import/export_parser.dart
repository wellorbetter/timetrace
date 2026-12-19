import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import '../people_vault/people_vault.dart';
import '../screen_sources/screen_sources.dart';

enum ExportKind {
  handoff('手机手记', 'json'),
  notes('三星笔记', 'txt'),
  telegram('Telegram', 'json'),
  whatsapp('WhatsApp', 'txt');

  const ExportKind(this.label, this.extension);
  final String label, extension;
}

String _decode(Uint8List bytes) {
  if (bytes.length >= 2) {
    final data = ByteData.sublistView(bytes);
    final mark = data.getUint16(0);
    if (mark == 0xfffe || mark == 0xfeff) {
      if (bytes.length.isOdd) throw const FormatException();
      final order = mark == 0xfffe ? Endian.little : Endian.big;
      return String.fromCharCodes([
        for (int n = 2; n < bytes.length; n += 2) data.getUint16(n, order),
      ]);
    }
  }
  return utf8.decode(bytes);
}

Iterable<SourceText> parseExport(
  ExportKind kind,
  Uint8List bytes,
  DateTime imported,
) sync* {
  final body = _decode(bytes).replaceAll('\r\n', '\n').trim();
  if (body.isEmpty || body.contains('\x00')) return;
  SourceText entry(String text, {DateTime? at, String identity = ''}) {
    final hash = sha256.convert(utf8.encode('$identity\n$text'));
    return SourceText(
      'init:${kind.name}:$hash',
      at == null ? '${kind.label} · 导入时间' : kind.label,
      at ?? imported,
      text,
    );
  }

  switch (kind) {
    case ExportKind.handoff:
      yield readShare(body);
    case ExportKind.notes:
      yield entry(body);
    case ExportKind.telegram:
      final chat = jsonDecode(body);
      if (chat case {'id': int chatId, 'messages': List messages}) {
        for (final item in messages) {
          if (item case {
            'type': 'message',
            'id': int id,
            'date_unixtime': String stamp,
            'text': final content,
          }) {
            final seconds = int.tryParse(stamp);
            if (seconds == null || seconds <= 0 || seconds > 8640000000000) {
              continue;
            }
            final text = switch (content) {
              String s => s,
              List chunks =>
                chunks
                    .map(
                      (piece) => switch (piece) {
                        String s => s,
                        {'text': String s} => s,
                        _ => '',
                      },
                    )
                    .join(),
              _ => '',
            };
            if (text.trim().isEmpty) continue;
            final sender = item['from'];
            yield entry(
              sender is String ? '$sender · $text' : text,
              at: DateTime.fromMillisecondsSinceEpoch(
                seconds * 1000,
                isUtc: true,
              ),
              identity: '$chatId/$id',
            );
          }
        }
      }
    case ExportKind.whatsapp:
      final starts = RegExp(
        r'^\u200e?\[?\d{1,4}[./-]\d{1,2}[./-]\d{1,4},?[ \u00a0]+\d{1,2}:\d{2}(?::\d{2})?(?:[ \u202f\u00a0]*[AaPp][Mm])?(?:\] | - )',
        multiLine: true,
      ).allMatches(body).map((m) => m.start).toList();
      for (var i = 0; i < starts.length; i++) {
        final row = body
            .substring(
              starts[i],
              i + 1 < starts.length ? starts[i + 1] : body.length,
            )
            .trim();
        yield entry(row);
      }
  }
}
