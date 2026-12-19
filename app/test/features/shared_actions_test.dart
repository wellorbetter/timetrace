import 'dart:convert';
import 'dart:io';
import 'package:timetrace_app/src/features/memory/follow_up.dart';
import 'package:timetrace_app/src/features/memory/local_share.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';

void main() {
  test(
    'permissions for postpone are independent, explicit and revocable',
    () async {
      final b = ProjectBook(null);
      addTearDown(b.dispose);
      final now = DateTime.now();
      final m = Moment.quick(now, project: 'Album', note: 'Sketch');
      b.put(m);
      final s = FollowUp(
        m.id,
        'Review',
        Trigger.project,
        now.add(const Duration(days: 1)),
      );
      b.steps[m.id] = s;
      final server = LocalShare(b, port: 0);
      final port = await server.start();
      addTearDown(server.close);
      final client = HttpClient();
      addTearDown(() => client.close(force: true));
      Future<(int, String)> call(String key, String operation) async {
        final request = await client.postUrl(
          Uri.parse('http://127.0.0.1:$port/follow/${s.id}'),
        );
        request.headers.set('x-follow-key', key);
        request.headers.set('x-confirm', operation);
        final response = await request.close();
        return (
          response.statusCode,
          await response.transform(utf8.decoder).join(),
        );
      }

      s.share('Preview', writable: true);
      expect((await call(s.pairing!, 'snooze')).$1, 403);
      s.share('Preview', writable: false, snooze: true);
      final key = s.pairing!;
      expect((await call(key, 'complete')).$1, 403);
      expect((await call(key, 'other')).$1, 403);
      b.setWorkProject('Album', true);
      Future<Map<String, dynamic>> readShared() async {
        final request = await client.getUrl(
          Uri.parse('http://127.0.0.1:$port/follow/${s.id}'),
        );
        request.headers.set('x-follow-key', key);
        final response = await request.close();
        expect(response.statusCode, 200);
        return jsonDecode(await response.transform(utf8.decoder).join());
      }

      expect(await readShared(), {'id': s.id, 'status': 'waiting'});
      expect((await call(key, 'snooze')).$1, HttpStatus.conflict);
      expect(s.later, isNull);
      b.setWorkMode(true);
      expect((await readShared())['summary'], 'Preview');
      final result = await call(key, 'snooze');
      expect(result.$1, 200);
      expect(jsonDecode(result.$2)['status'], 'waiting');
      expect(result.$2, isNot(contains('Preview')));
      expect(s.later!.difference(now).inMinutes, 60);
      expect((await call(key, 'snooze')).$1, 403);
      expect(FollowUp.fromJson(s.toJson()).canSnooze, isTrue);
      s.unlink();
      expect((await call(key, 'snooze')).$1, 403);
    },
  );
}
