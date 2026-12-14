import 'dart:io';
import 'package:sqlite3/sqlite3.dart';

enum Responsibility { none, self, other, cancelled }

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
      CREATE TABLE IF NOT EXISTS work_events(
        event INTEGER PRIMARY KEY REFERENCES events ON DELETE CASCADE
      );
      CREATE VIEW IF NOT EXISTS scoped_events AS SELECT e.*,
        EXISTS(SELECT 1 FROM work_events w WHERE w.event=e.id) AS work FROM events e;
      CREATE VIEW IF NOT EXISTS recall_scoped AS SELECT * FROM scoped_events WHERE (SELECT enabled FROM settings)=1;
      CREATE TABLE IF NOT EXISTS action_details(
        event INTEGER PRIMARY KEY REFERENCES events ON DELETE CASCADE,
        owner TEXT NOT NULL, due INTEGER
      );
      CREATE TABLE IF NOT EXISTS agent_permissions(
        id INTEGER PRIMARY KEY CHECK(id=1), local_planning INTEGER NOT NULL DEFAULT 0,
        personal_nudges INTEGER NOT NULL DEFAULT 0
      );
      INSERT OR IGNORE INTO agent_permissions(id) VALUES(1);
      CREATE TABLE IF NOT EXISTS saved_inbox(
        source TEXT PRIMARY KEY, app TEXT NOT NULL, at INTEGER NOT NULL,
        raw TEXT NOT NULL, work INTEGER NOT NULL
      );
      CREATE TABLE IF NOT EXISTS review_queue(
        event INTEGER PRIMARY KEY REFERENCES events ON DELETE CASCADE
      );
      CREATE VIEW IF NOT EXISTS recall_agenda AS
        SELECT e.*,p.name,COALESCE(d.owner,CASE WHEN e.task=1 THEN 'self' ELSE 'none' END) AS owner,d.due
        FROM recall_scoped e JOIN recall_people p ON p.id=e.person
        LEFT JOIN action_details d ON d.event=e.id;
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
    bool work = false,
    int? replaces,
    Responsibility? owner,
    DateTime? due,
  }) {
    if (source.text.trim().isEmpty || summary.trim().isEmpty) {
      throw ArgumentError('Text required');
    }
    final responsible =
        owner ?? (task ? Responsibility.self : Responsibility.none);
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
          responsible == Responsibility.self,
        ],
      );
      final inserted = db.updatedRows > 0;
      final event = db.lastInsertRowId;
      if (inserted && work) setWork(event, true);
      if (inserted && replaces != null) {
        db.execute(
          '''UPDATE events SET historical=1 WHERE id=? AND person=? AND historical=0 AND id<>?
             AND id IN (SELECT id FROM scoped_events WHERE work=?)''',
          [replaces, person, event, work],
        );
        if (db.updatedRows != 1) {
          throw StateError('Select a current event for this person');
        }
        db.execute('INSERT INTO revisions(updated,prior) VALUES(?,?)', [
          event,
          replaces,
        ]);
      }
      if (inserted) {
        if (owner != null || due != null) setAction(event, responsible, due);
        db.execute('DELETE FROM saved_inbox WHERE source=?', [source.key]);
      }
      db.execute('RELEASE save_event');
      return inserted;
    } catch (_) {
      db.execute('ROLLBACK TO save_event; RELEASE save_event');
      rethrow;
    }
  }

  Row get permissions => db.select('SELECT * FROM agent_permissions').single;
  void allowPlanning(bool on) =>
      db.execute('UPDATE agent_permissions SET local_planning=?', [on]);
  void allowPersonalNudges(bool on) =>
      db.execute('UPDATE agent_permissions SET personal_nudges=?', [on]);

  void setAction(int event, Responsibility owner, DateTime? due) {
    db.execute('SAVEPOINT change_action');
    try {
      db.execute(
        'UPDATE events SET task=?,done=0 WHERE id=? AND historical=0',
        [owner == Responsibility.self, event],
      );
      if (db.updatedRows != 1) throw StateError('Select a current record');
      db.execute('INSERT OR REPLACE INTO action_details VALUES(?,?,?)', [
        event,
        owner.name,
        owner == Responsibility.self ? due?.millisecondsSinceEpoch : null,
      ]);
      db.execute('DELETE FROM review_queue WHERE event=?', [event]);
      db.execute('RELEASE change_action');
    } catch (_) {
      db.execute('ROLLBACK TO change_action; RELEASE change_action');
      rethrow;
    }
  }

  void setWork(int id, bool work) => db.execute(
    work
        ? 'INSERT OR IGNORE INTO work_events(event) VALUES(?)'
        : 'DELETE FROM work_events WHERE event=?',
    [id],
  );

  List<Row> workReview(DateTime now) {
    final day = now.toLocal();
    final start = DateTime(day.year, day.month, day.day - 6);
    return db.select(
      """SELECT e.*,p.name,d.due,CASE WHEN d.owner='cancelled' THEN '已取消' WHEN d.owner='other' THEN '等待对方' WHEN task=0 THEN '进展记录'
      WHEN done=1 THEN '已完成' ELSE '仍需跟进' END AS section
      FROM scoped_events e JOIN people p ON p.id=e.person LEFT JOIN action_details d ON d.event=e.id
      WHERE work=1 AND historical=0 AND ((at>=? AND at<=?) OR (task=1 AND done=0))
      ORDER BY d.due IS NULL,d.due,at DESC,e.id DESC""",
      [start.millisecondsSinceEpoch, now.millisecondsSinceEpoch],
    );
  }

  List<Row> timeline(
    int person, {
    String query = '',
    bool pending = false,
    bool? work,
    bool history = true,
  }) {
    final term = query.trim();
    final long = term.runes.length >= 3;
    return db.select(
      """SELECT e.*, revisions.prior AS replaces,d.owner,d.due FROM scoped_events e LEFT JOIN action_details d ON d.event=e.id
      LEFT JOIN revisions ON revisions.updated=e.id WHERE person=?
      ${work == null ? '' : 'AND work=?'}
      ${pending ? 'AND task=1 AND done=0' : ''}
      ${pending || !history ? 'AND historical=0' : ''}
      ${long ? 'AND id IN (SELECT rowid FROM words WHERE words MATCH ?)' : 'AND (instr(summary,?) OR instr(raw,?))'}
      ORDER BY at DESC,id DESC LIMIT 100""",
      [
        person,
        ?work,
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
