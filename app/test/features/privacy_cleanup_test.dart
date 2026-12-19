import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timetrace_app/src/features/privacy_cleanup/privacy_cleanup.dart';
import 'package:timetrace_app/src/features/browsing/data/diary_candidate_repository.dart';
import 'package:timetrace_app/src/features/browsing/domain/diary_candidate.dart';
import 'package:timetrace_app/src/features/browsing/providers/diary_generation_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetrace_app/src/features/memory/project_book.dart';

void main() {
  test('links remain selectable without exposing the deleted source', () {
    final b = ProjectBook(null);
    addTearDown(b.dispose);
    final m = Moment.quick(DateTime(2026), project: 'Album', note: 'Sketch');
    b.put(m);
    b.link('a', [m.id]);
    b.link('b', [m.id]);
    b.forget(m.id);
    expect(linkedDrafts(b, m.id), {'a', 'b'});
    expect(sourceLabel(b, m.id), isNot(contains('Album')));
  });
  test(
    'purge only linked candidate revisions and refresh repository',
    () async {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final repo = FileDiaryCandidateRepository(directory: () => dir);
      final c = ProviderContainer(
        overrides: [diaryCandidateRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(c.dispose);
      final notifier = c.read(diaryCandidatesProvider.notifier);
      await notifier.ensureLoaded();
      DiaryCandidate make(String id) => DiaryCandidate(
        id: id,
        source: DiaryCandidateSource.local,
        startUtc: '2026-01-01T00:00:00.000Z',
        endUtc: '2026-01-02T00:00:00.000Z',
        saveDate: '2026-01-01',
        content: 'Synthetic',
        capturedAtUtc: DateTime.utc(2026),
      );
      await repo.put(make('first'));
      await repo.put(make('first').copyWith(revision: 1));
      await repo.put(make('other'));
      await notifier.load();
      expect(c.read(diaryCandidatesProvider).items, hasLength(2));
      expect(await notifier.eraseDrafts({'first'}), isTrue);
      expect((await repo.load()).candidates.single.id, 'other');
      expect(c.read(diaryCandidatesProvider).items.keys, ['other']);
      notifier.replace(make('pending'));
      expect(await notifier.eraseDrafts({'pending'}), isFalse);
    },
  );
}
