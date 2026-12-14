import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart' show rootBundle;
import '../people_vault/people_vault.dart';

enum Suggestion { ignore, record, update, remind }

class Candidate {
  const Candidate(
    this.source,
    this.summary,
    this.action, {
    this.fromModel = false,
    this.owner = Responsibility.none,
    this.due,
  });
  final SourceText source;
  final String summary;
  final Suggestion action;
  final bool fromModel;
  final Responsibility owner;
  final DateTime? due;
}

class LocalJev {
  LocalJev({this.budget = 12, this.port = 11434, this.readAsset});
  final Future<String> Function(String)? readAsset;
  final int budget, port;
  int calls = 0;
  final Map<String, String> _recent = {};

  static Candidate offline(SourceText source) {
    final text = source.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final summary = String.fromCharCodes(text.runes.take(96));
    if (RegExp('改到|改期|推迟|提前到|改成|延期|改为').hasMatch(text)) {
      return Candidate(source, summary, Suggestion.update);
    }
    if (RegExp('不用提醒|不必提醒|别再提醒|不要提醒|取消|不需要了|不去了|不再需要').hasMatch(text)) {
      return Candidate(
        source,
        summary,
        Suggestion.update,
        owner: Responsibility.cancelled,
      );
    }
    if (RegExp('(?:她|他|对方|别人)(?:会|说|已|答应)|答应(?:帮|替|给)我|帮我拿').hasMatch(text)) {
      return Candidate(
        source,
        summary,
        Suggestion.record,
        owner: Responsibility.other,
      );
    }
    if (!RegExp('已经|完成了|不用|不会|没有答应|没答应|不需要|不必|不用再|还了|已办|[?？]').hasMatch(text) &&
        RegExp('记得|提醒我|别忘|我会|我答应|务必|我要|我来').hasMatch(text)) {
      return Candidate(
        source,
        summary,
        Suggestion.remind,
        owner: Responsibility.self,
      );
    }
    return Candidate(source, summary, Suggestion.record);
  }

  Future<Candidate?> judge(SourceText source, {bool model = false}) async {
    final text = source.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.isEmpty || _recent[source.app] == text) return null;
    _recent[source.app] = text;
    if (model && calls < budget) {
      calls++;
      final http = HttpClient()..findProxy = (_) => 'DIRECT';
      try {
        final data = await _infer(
          http,
          String.fromCharCodes(text.runes.take(1200)),
          source.at,
        ).timeout(const Duration(seconds: 12));
        if (data case {'action': String code, 'summary': String summary}) {
          final action = Suggestion.values
              .where((a) => a.name == code)
              .firstOrNull;
          if (action == Suggestion.ignore) return null;
          if (action != null &&
              summary.trim().isNotEmpty &&
              summary.runes.length <= 120) {
            final owner = Responsibility.values
                .where((v) => v.name == data['owner'])
                .firstOrNull;
            if (owner == null && action == Suggestion.remind) {
              return Candidate(
                source,
                summary.trim(),
                Suggestion.record,
                fromModel: true,
              );
            }
            final due = data['due'];
            final when = due is String && due.isNotEmpty
                ? DateTime.tryParse(due)?.toLocal()
                : null;
            final effective =
                action == Suggestion.remind && owner != Responsibility.self
                ? Suggestion.record
                : action;
            return Candidate(
              source,
              summary.trim(),
              effective,
              fromModel: true,
              owner:
                  effective == Suggestion.record && owner == Responsibility.self
                  ? Responsibility.none
                  : owner ?? Responsibility.none,
              due: when,
            );
          }
        }
      } on Exception {
        // A failed local pass leaves the original available for manual review.
      } finally {
        http.close(force: true);
      }
    }
    return offline(source);
  }

  Future<Object?> _infer(HttpClient client, String text, DateTime at) async {
    final prompts = await Future.wait(
      ['memory-extract', 'memory-reflect'].map(
        (section) =>
            (readAsset ?? rootBundle.loadString)('assets/prompts/$section.md'),
      ),
    );
    final req = await client.postUrl(Uri.http('127.0.0.1:$port', '/api/chat'));
    req.followRedirects = false;
    req.headers.contentType = ContentType.json;
    req.write(
      jsonEncode({
        'model': 'qwen3:0.6b',
        'stream': false,
        'think': false,
        'options': {'temperature': 0, 'num_predict': 240},
        'messages': [
          {
            'role': 'system',
            'content':
                '${prompts.join("\n")}\n记录时间 ${at.toLocal().toIso8601String()}',
          },
          {'role': 'user', 'content': text},
        ],
        'format': {
          'type': 'object',
          'properties': {
            'action': {
              'type': 'string',
              'enum': Suggestion.values.map((a) => a.name).toList(),
            },
            'summary': {'type': 'string'},
            'owner': {
              'type': 'string',
              'enum': Responsibility.values.map((r) => r.name).toList(),
            },
            'due': {'type': 'string'},
          },
          'required': ['action', 'summary', 'owner', 'due'],
        },
      }),
    );
    final response = await req.close();
    if (response.statusCode != 200) return null;
    final payload = jsonDecode(await utf8.decoder.bind(response).join());
    if (payload case {'message': {'content': String content}}) {
      return jsonDecode(content);
    }
    return null;
  }
}
