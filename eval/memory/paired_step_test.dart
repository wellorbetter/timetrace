import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';
import 'package:timetrace_app/src/features/memory/follow_up.dart';
import 'package:timetrace_app/src/features/memory/resume_strip.dart';
import 'package:timetrace_app/src/features/memory/local_share.dart';

import 'paired/lib/services/shared_step.dart';

void main() {
  test(
    'cross-day, single scope, real loopback client, server and reload',
    () async {
      final now = DateTime.now();
      final scratch = Directory.systemTemp.createTempSync('shared-step');
      addTearDown(() => scratch.deleteSync(recursive: true));
      final file = File('${scratch.path}/book.json');
      final b = ProjectBook(file);
      final m = Moment(
        now.subtract(const Duration(days: 3)),
        now.subtract(const Duration(days: 2)),
        'Editor',
        'Album',
        'Import',
      );
      b.put(m);
      final step = FollowUp(
        m.id,
        'Check',
        Trigger.project,
        now.add(const Duration(days: 1)),
      );
      b.steps[m.id] = step;
      final server = LocalShare(b, port: 0);
      final port = (await server.start())!;
      addTearDown(() {
        server.close();
        b.dispose();
      });
      SharedStepClient fresh() =>
          SharedStepClient(File('${scratch.path}/paired.txt'), port: port);
      String code() => step.id + '.' + step.pairing!;
      step.share('Check import', writable: false);
      b.save();
      final first = fresh();
      expect((await first.read(pair: code()))!.summary, 'Check import');
      b.setWorkProject('Album', true);
      final blocked = await first.read();
      expect(blocked?.status, 'waiting');
      expect(blocked?.summary, isEmpty);
      expect(first.paired, isTrue);
      b.setWorkMode(true);
      expect((await fresh().read())?.summary, 'Check import');
      b.setWorkMode(false);
      b.setWorkProject('Album', false);
      first.markSeen();
      expect(fresh().unseen, isFalse);
      expect(await first.read(confirmed: true), isNull);
      expect(step.status, FollowStatus.active);
      step.share('Check import', writable: false, snooze: true);
      b.save();
      final delay = fresh();
      expect((await delay.read(pair: code()))!.canSnooze, isTrue);
      final suspended = await delay.read(snooze: true);
      expect(suspended!.status, 'waiting');
      expect(suspended.summary, isEmpty);
      expect(step.later!.difference(now).inMinutes, 60);
      expect((await fresh().read())!.status, 'waiting');
      step.unlink();
      b.save();
      expect(await delay.read(), isNull);
      step.later = null;
      step.share('Check import', writable: true);
      b.save();
      final second = fresh();
      expect((await second.read(pair: code()))!.canFinish, isTrue);
      expect((await second.read(confirmed: true))!.status, 'done');
      expect((await fresh().read())!.status, 'done');
      final reloaded = ProjectBook(file);
      expect(resumeProject(reloaded, 'Album', now), isEmpty);
      reloaded.dispose();
      step.unlink();
      b.save();
      expect(await second.read(), isNull);
      expect(fresh().paired, isFalse);
    },
  );
}
