import '../people_vault/people_vault.dart';
import '../local_jev/local_jev.dart';

class ImportBook {
  ImportBook(this.vault) {
    vault.db.execute("""CREATE TABLE IF NOT EXISTS imports(
     event INTEGER PRIMARY KEY REFERENCES events ON DELETE CASCADE, batch INTEGER NOT NULL
   )""");
  }
  final PeopleVault vault;

  List<({int batch, int count})> get batches => [
    for (final row in vault.db.select(
      'SELECT batch,count(*) AS n FROM imports GROUP BY batch ORDER BY batch DESC',
    ))
      (batch: row['batch'] as int, count: row['n'] as int),
  ];

  int commit(int target, Iterable<SourceText> records, {bool work = false}) {
    final db = vault.db;
    final stamp = DateTime.now().microsecondsSinceEpoch;
    var count = 0;
    db.execute('BEGIN IMMEDIATE');
    try {
      for (final item in records) {
        if (vault.contains(item.key)) continue;
        if (target == 0 && count == 0) {
          db.execute(
            "INSERT OR IGNORE INTO people VALUES(0,'我的笔记','','自己','')",
          );
        }
        final summary = String.fromCharCodes(
          item.text.replaceAll(RegExp(r'\s+'), ' ').runes.take(96),
        );
        vault.save(target, item, summary, work: work);
        final event = db.select('SELECT id FROM events WHERE source=?', [
          item.key,
        ]).single['id'];
        db.execute('INSERT INTO imports(event,batch) VALUES(?,?)', [
          event,
          stamp,
        ]);
        final proposal = LocalJev.offline(item);
        if (proposal.action != Suggestion.record ||
            proposal.owner == Responsibility.other) {
          db.execute('INSERT INTO review_queue(event) VALUES(?)', [event]);
        }
        count++;
      }
      db.execute('COMMIT');
      return count;
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void undo(int batch) {
    vault.db.execute(
      'DELETE FROM events WHERE id IN (SELECT event FROM imports WHERE batch=?)',
      [batch],
    );
  }
}
