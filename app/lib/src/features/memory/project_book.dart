import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final projectBookProvider = Provider<ProjectBook>((ref) {
  final root = Platform.environment['LOCALAPPDATA'];
  final book = ProjectBook(
    Platform.isWindows && root != null
        ? File('$root/TimeTrace/project-notes.json')
        : null,
  );
  ref.onDispose(book.dispose);
  return book;
});

class Moment {
  const Moment(
    this.start,
    this.end,
    this.app,
    this.project,
    this.note, {
    this.excluded = false,
  });
  final DateTime start, end;
  final String app, project, note;
  final bool excluded;
  String get id =>
      '${start.microsecondsSinceEpoch}-${end.microsecondsSinceEpoch}';
  String get stamp => start.toLocal().toString().substring(0, 16);
  Map<String, dynamic> toJson() => {
    'from': start.toUtc().toIso8601String(),
    'to': end.toUtc().toIso8601String(),
    'app': app,
    'project': project,
    'note': note,
    'excluded': excluded,
  };
  Moment.fromJson(Map<String, dynamic> data)
    : this(
        DateTime.parse(data['from']),
        DateTime.parse(data['to']),
        data['app'],
        data['project'],
        data['note'],
        excluded: data['excluded'],
      );
}

class ProjectBook extends ChangeNotifier {
  ProjectBook(this.file) {
    if (file == null || !file!.existsSync()) return;
    final data = jsonDecode(file!.readAsStringSync()) as Map<String, dynamic>;
    for (final row in (data['links'] as Map? ?? {}).entries) {
      links[row.key] = List<String>.from(row.value);
    }
    for (final item in data['moments']) {
      final m = Moment.fromJson(item);
      moments[m.id] = m;
    }
    for (final row in data['aliases']) {
      aliases.add((
        app: row['app'] as String,
        alias: row['alias'] as String,
        project: row['project'] as String,
      ));
    }
  }
  final File? file;
  final links = <String, List<String>>{};
  void link(String candidate, Iterable<String> ids) {
    if (ids.isEmpty) return;
    links[candidate] = ids.toList();
    save();
  }

  final moments = <String, Moment>{};
  final aliases = <({String app, String alias, String project})>{};
  Iterable<Moment> get visible => moments.values.where((m) => !m.excluded);
  Iterable<Moment> between(DateTime start, DateTime end) =>
      visible.where((m) => m.start.isBefore(end) && m.end.isAfter(start));

  String? match(String app, String title) {
    final hits = aliases
        .where(
          (rule) =>
              rule.app == app &&
              title.toLowerCase().contains(rule.alias.toLowerCase()),
        )
        .map((rule) => rule.project)
        .toSet();
    return hits.length == 1 ? hits.single : null;
  }

  List<Moment> search(String query) {
    final term = query.trim().toLowerCase();
    return visible
        .where(
          (m) => [
            m.project,
            m.note,
            m.app,
            m.stamp,
          ].any((value) => value.toLowerCase().contains(term)),
        )
        .toList()
      ..sort((a, b) => b.start.compareTo(a.start));
  }

  void forget(String id) {
    moments.remove(id);
    // Candidate links contain only timestamps. A missing target is shown as unavailable.
    save();
  }

  void put(Moment m) {
    moments[m.id] = m;
    save();
  }

  void save() {
    if (file != null) {
      file!.parent.createSync(recursive: true);
      final next = File('${file!.path}.new');
      next.writeAsStringSync(
        jsonEncode({
          'links': links,
          'moments': moments.values.toList(),
          'aliases': [
            for (final r in aliases)
              {'app': r.app, 'alias': r.alias, 'project': r.project},
          ],
        }),
        flush: true,
      );
      next.renameSync(file!.path);
    }
    notifyListeners();
  }
}
