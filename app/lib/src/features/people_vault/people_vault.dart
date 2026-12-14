import 'dart:io';
import 'package:sqlite3/sqlite3.dart';

class SourceText {
  const SourceText(this.key, this.app, this.at, this.text);
  final String key, app, text;
  final DateTime at;
}

class PeopleVault {
  static PeopleVault open() {
    final root = Platform.environment['LOCALAPPDATA'];
    if (root == null) {
      throw const FileSystemException('Missing local application directory');
    }
    final folder = Directory('$root/TimeTrace')..createSync(recursive: true);
    return PeopleVault(sqlite3.open('${folder.path}/people.sqlite'));
  }

  PeopleVault(this.db) {
    db.execute("""
      PRAGMA foreign_keys=ON;
      CREATE TABLE IF NOT EXISTS settings(
        id INTEGER PRIMARY KEY CHECK(id=1), enabled INTEGER DEFAULT 0,
        profile TEXT DEFAULT '', goals TEXT DEFAULT ''
      );
      INSERT OR IGNORE INTO settings(id) VALUES(1);
      CREATE TABLE IF NOT EXISTS people(
        id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
        alias TEXT NOT NULL, relation TEXT NOT NULL, note TEXT NOT NULL
      );
      CREATE TABLE IF NOT EXISTS events(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        person INTEGER NOT NULL REFERENCES people ON DELETE CASCADE,
        source TEXT UNIQUE NOT NULL, app TEXT NOT NULL, at INTEGER NOT NULL,
        raw TEXT NOT NULL, summary TEXT NOT NULL, task INTEGER NOT NULL,
        done INTEGER NOT NULL DEFAULT 0, historical INTEGER NOT NULL DEFAULT 0
      );
      CREATE TABLE IF NOT EXISTS revisions(
        updated INTEGER PRIMARY KEY REFERENCES events ON DELETE CASCADE,
        prior INTEGER UNIQUE NOT NULL REFERENCES events ON DELETE CASCADE
      );
      CREATE INDEX IF NOT EXISTS timeline ON events(person,at DESC);
      CREATE VIRTUAL TABLE IF NOT EXISTS words USING fts5(summary,raw,tokenize='trigram');
      CREATE TRIGGER IF NOT EXISTS index_event AFTER INSERT ON events BEGIN
        INSERT INTO words(rowid,summary,raw) VALUES(new.id,new.summary,new.raw);
      END;
      CREATE TRIGGER IF NOT EXISTS forget_event AFTER DELETE ON events BEGIN
        DELETE FROM words WHERE rowid=old.id;
      END;
      CREATE VIEW IF NOT EXISTS recall_people AS SELECT * FROM people
        WHERE (SELECT enabled FROM settings)=1;
      CREATE VIEW IF NOT EXISTS recall_events AS SELECT * FROM events
        WHERE (SELECT enabled FROM settings)=1;
    """);
  }

  final Database db;
  Row get settings => db.select('SELECT * FROM settings').single;
  void allowQueries(bool value) =>
      db.execute('UPDATE settings SET enabled=?', [value]);
  void describe(String profile, String goals) =>
      db.execute('UPDATE settings SET profile=?,goals=?', [profile, goals]);

  List<Row> people([String name = '']) => db.select(
    "SELECT * FROM people WHERE ?='' OR name=? OR alias=? ORDER BY id",
    [name, name, name],
  );

  int person(
    String name, {
    String alias = '',
    String relation = '',
    String note = '',
    int? id,
  }) {
    if (name.trim().isEmpty) throw ArgumentError('Name required');
    db.execute(
      '''INSERT INTO people(id,name,alias,relation,note) VALUES(?,?,?,?,?)
      ON CONFLICT(id) DO UPDATE SET name=excluded.name,alias=excluded.alias,
      relation=excluded.relation,note=excluded.note''',
      [id, name.trim(), alias.trim(), relation.trim(), note.trim()],
    );
    return id ?? db.lastInsertRowId;
  }

  bool contains(String key) =>
      db.select('SELECT 1 FROM events WHERE source=?', [key]).isNotEmpty;

  bool save(
    int person,
    SourceText source,
    String summary, {
    bool task = false,
    int? replaces,
  }) {
    if (source.text.trim().isEmpty || summary.trim().isEmpty) {
      throw ArgumentError('Text required');
    }
    db.execute('SAVEPOINT save_event');
    try {
      db.execute(
        '''INSERT INTO events(person,source,app,at,raw,summary,task)
        VALUES(?,?,?,?,?,?,?) ON CONFLICT(source) DO NOTHING''',
        [
          person,
          source.key,
          source.app,
          source.at.millisecondsSinceEpoch,
          source.text,
          summary.trim(),
          task,
        ],
      );
      final inserted = db.updatedRows > 0;
      if (inserted && replaces != null) {
        db.execute(
          'UPDATE events SET historical=1 WHERE id=? AND person=? AND historical=0 AND id<>?',
          [replaces, person, db.lastInsertRowId],
        );
        if (db.updatedRows != 1) {
          throw StateError('Select a current event for this person');
        }
        db.execute('INSERT INTO revisions(updated,prior) VALUES(?,?)', [
          db.lastInsertRowId,
          replaces,
        ]);
      }
      db.execute('RELEASE save_event');
      return inserted;
    } catch (_) {
      db.execute('ROLLBACK TO save_event; RELEASE save_event');
      rethrow;
    }
  }

  List<Row> timeline(
    int person, {
    String query = '',
    bool pending = false,
    bool history = true,
  }) {
    final term = query.trim();
    final long = term.runes.length >= 3;
    return db.select(
      """SELECT events.*, revisions.prior AS replaces FROM events
      LEFT JOIN revisions ON revisions.updated=events.id WHERE person=?
      ${pending ? 'AND task=1 AND done=0' : ''}
      ${pending || !history ? 'AND historical=0' : ''}
      ${long ? 'AND id IN (SELECT rowid FROM words WHERE words MATCH ?)' : 'AND (instr(summary,?) OR instr(raw,?))'}
      ORDER BY at DESC,id DESC LIMIT 100""",
      [
        person,
        if (long) '"${term.replaceAll('"', '""')}"' else ...[term, term],
      ],
    );
  }

  void finish(int id) =>
      db.execute('UPDATE events SET done=1 WHERE id=? AND task=1', [id]);
  void forget(int id) => db.execute('DELETE FROM events WHERE id=?', [id]);
  void removePerson(int id) =>
      db.execute('DELETE FROM people WHERE id=?', [id]);
  void close() => db.close();
}
