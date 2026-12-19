import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../people_vault/people_vault.dart';

SourceText readShare(String data) {
  if (jsonDecode(data) case {
    'version': 1,
    'id': String id,
    'at': int ms,
    'text': String text,
  }) {
    if (RegExp(r'^[a-zA-Z0-9-]{1,64}$').hasMatch(id) &&
        ms > 0 &&
        ms < 8640000000000000 &&
        text.trim().isNotEmpty &&
        text.length <= 32000) {
      return SourceText(
        'share:$id',
        'Android',
        DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
        text,
      );
    }
  }
  throw const FormatException('Unsupported record');
}

class ScreenSession {
  ScreenSession(
    this.app,
    this.started, {
    this.port = 3030,
    this.token = '',
    this.pageSize = 50,
  }) : _cursor = started {
    if (app.trim().isEmpty) throw ArgumentError('Select one app');
  }
  final String app, token;
  final int port, pageSize;
  final DateTime started;
  DateTime _cursor;
  final Set<String> _seen = {};
  final _client = HttpClient()..findProxy = (_) => 'DIRECT';
  bool _active = true;
  void stop() {
    _active = false;
    _client.close(force: true);
  }

  Future<List<SourceText>> poll(DateTime until) async {
    if (!_active) return [];
    final batch = <String, SourceText>{};
    try {
      for (int offset = 0; _active; offset += pageSize) {
        final uri = Uri.http('127.0.0.1:$port', '/search', {
          'app_name': app,
          'content_type': 'ocr',
          'limit': '$pageSize',
          'offset': '$offset',
          'start_time': _cursor.toUtc().toIso8601String(),
          'end_time': until.toUtc().toIso8601String(),
        });
        final data = await _page(uri).timeout(const Duration(seconds: 8));
        if (!_active) return [];
        for (final row in data) {
          if (row case {
            'type': 'OCR',
            'content': {
              'frame_id': int frame,
              'timestamp': String stamp,
              'app_name': String name,
              'text': String text,
            },
          }) {
            final at = DateTime.tryParse(stamp);
            if (name != app ||
                at == null ||
                at.isBefore(_cursor) ||
                at.isAfter(until) ||
                text.trim().isEmpty) {
              continue;
            }
            final key = 'screen:$frame:${at.microsecondsSinceEpoch}';
            if (!_seen.contains(key)) {
              batch[key] = SourceText(key, name, at, text);
            }
          }
        }
        if (data.length < pageSize) break;
      }
    } on Exception {
      if (!_active) return [];
      rethrow;
    }
    // OCR may complete after capture. Overlap recent pages without re-emitting frames.
    final overlap = until.subtract(const Duration(minutes: 2));
    if (overlap.isAfter(_cursor)) _cursor = overlap;
    _seen.addAll(batch.keys);
    return batch.values.toList()..sort((a, b) => a.at.compareTo(b.at));
  }

  Future<List> _page(Uri uri) async {
    final request = await _client.getUrl(uri);
    request.followRedirects = false;
    if (token.isNotEmpty) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    final response = await request.close();
    if (response.statusCode != 200) {
      throw const HttpException('Screen source unavailable');
    }
    final value = jsonDecode(await utf8.decoder.bind(response).join());
    if (value case {'data': List rows}) return rows;
    throw const FormatException('Expected OCR list');
  }
}
