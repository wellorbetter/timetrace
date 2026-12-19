import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/follow_up.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';
import 'package:timetrace_app/src/features/memory/local_share.dart';

void main() {
  test(
    'loopback grants, read only, explicit idempotent completion, restart and revocation',
    () async {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/notes.json');
      final b = ProjectBook(file);
      final now = DateTime.now();
      final m = Moment(
        now,
        now.add(const Duration(minutes: 1)),
        'Editor',
        'Album',
        'not shared',
      );
      b.put(m);
      final step = FollowUp(
        m.id,
        'private action',
        Trigger.project,
        now.add(const Duration(days: 1)),
      );
      b.steps[m.id] = step;
      final service = LocalShare(b, port: 0);
      final port = await service.start();
      final client = HttpClient()..findProxy = (_) => 'DIRECT';
      addTearDown(() {
        service.close();
        client.close();
        b.dispose();
      });
      Future<(int, String)> call(
        String? key, {
        bool finish = false,
        bool confirm = true,
        String? id,
      }) async {
        final req = await client.openUrl(
          finish ? 'POST' : 'GET',
          Uri.parse('http://127.0.0.1:$port/follow/${id ?? step.id}'),
        );
        if (key != null) req.headers.set('x-follow-key', key);
        if (finish && confirm) req.headers.set('x-confirm', 'complete');
        final res = await req.close();
        return (res.statusCode, await res.transform(utf8.decoder).join());
      }

      expect((await call(null)).$1, 403);
      step.share('Check', writable: false);
      final old = step.pairing;
      expect((await call(old, id: 'other')).$1, 403);
      expect((await call(old, finish: true)).$1, 403);
      final body = jsonDecode((await call(old)).$2);
      expect(body, {
        'summary': 'Check',
        'id': step.id,
        'status': 'open',
        'canFinish': false,
      });
      step.share('Check', writable: true);
      expect((await call(old)).$1, 403);
      final key = step.pairing;
      expect((await call(key, finish: true, confirm: false)).$1, 403);
      for (var i = 0; i < 2; i++) {
        expect(
          jsonDecode((await call(key, finish: true)).$2)['status'],
          'done',
        );
      }
      expect(ProjectBook(file).steps[m.id]!.status, FollowStatus.done);
      step.unlink();
      expect((await call(key)).$1, 403);
    },
  );
}
