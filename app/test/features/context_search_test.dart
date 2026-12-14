import 'dart:convert';
import 'dart:io';
import 'package:timetrace_app/src/features/context_search/context_search.dart';
import 'package:timetrace_app/src/features/memory_questions/memory_questions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';

void main() {
  test(
    'local synonyms and follow-up subject, context switch and forgetting',
    () {
      final b = ProjectBook(null);
      addTearDown(b.dispose);
      final now = DateTime(2026, 5, 10);
      final m = Moment.quick(
        now,
        project: '相册',
        note: '为了保存照片',
        decision: true,
      );
      b.put(m);
      b.put(
        Moment.quick(
          now.add(const Duration(minutes: 1)),
          project: '海报',
          note: '复核',
        ),
      );
      final scope = RecallScope();
      expect(
        askBook(
          b,
          scope.resolve(b, '今天相册拍板', remember: true),
          now,
        ).single.source,
        m,
      );
      expect(askBook(b, scope.resolve(b, '那为什么'), now).single.source, m);
      expect(askBook(b, '备份图片', now).single.source, m);
      expect(scope.resolve(b, '海报', remember: true), '海报');
      expect(askBook(b, scope.resolve(b, '为什么'), now), isEmpty);
      b.forget(m.id);
      expect(askBook(b, '备份图片', now), isEmpty);
    },
  );
  test(
    'real local embedding request to a synthetic service ranks paraphrases',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((r) async {
        expect(r.uri.path, '/api/embed');
        final body = jsonDecode(
          await r.cast<List<int>>().transform(utf8.decoder).join(),
        );
        expect(body['input'], ['query', 'first', 'second']);
        r.response.write(
          jsonEncode({
            'embeddings': [
              [1, 0],
              [0, 1],
              [1, 0],
            ],
          }),
        );
        await r.response.close();
      });
      expect(await rankLocal(['query', 'first', 'second'], port: server.port), [
        1,
      ]);
    },
  );
}
