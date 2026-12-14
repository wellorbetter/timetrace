import 'dart:async';
import 'follow_up.dart';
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
    this.decision = false,
  });
  // A manually written note has one instant and no attributed app or usage.
  Moment.quick(
    DateTime at, {
    String project = '',
    String note = '',
    bool decision = false,
  }) : this(at, at, '', project, note, decision: decision);
  bool get isNote => start.isAtSameMomentAs(end);

  final DateTime start, end;
  final String app, project, note;
  final bool excluded, decision;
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
    'decision': decision,
  };
  Moment.fromJson(Map<String, dynamic> data)
    : this(
        DateTime.parse(data['from']),
        DateTime.parse(data['to']),
        data['app'],
        data['project'],
        data['note'],
        excluded: data['excluded'],
        decision: data['decision'] ?? false,
      );
}

class ProjectBook extends ChangeNotifier {
  ProjectBook(this.file) {
    workMode = _workSwitch?.existsSync() ?? false;
    if (file == null || !file!.existsSync()) return;
    final data = jsonDecode(file!.readAsStringSync()) as Map<String, dynamic>;
    for (final row in (data['links'] as Map? ?? {}).entries) {
      links[row.key] = List<String>.from(row.value);
    }
    for (final entry in (data['sources'] as Map? ?? {}).entries) {
      sources[entry.key] = [for(final row in entry.value) Moment.fromJson(row)];
    }
    for (final item in data['moments']) {
      final m = Moment.fromJson(item);
      moments[m.id] = m;
    }
    for (final row in data['steps'] ?? []) {
      final step = FollowUp.fromJson(row);
      steps[step.source] = step;
    }
    workProjects.addAll(List<String>.from(data['workProjects'] ?? []));
    goals.addAll(Map<String, String>.from(data['goals'] ?? {}));
    ignored.addAll(List<String>.from(data['ignored'] ?? []));
    preferences.addAll(Map<String, String>.from(data['preferences'] ?? {}));
    reviewed.addAll(Map<String, bool>.from(data['reviewed'] ?? {}));
    latest.addAll(Map<String, String>.from(data['latest'] ?? {}));
    repeated.addAll(List<String>.from(data['repeated'] ?? []));
    dirty.addAll(
      List<String>.from(data['dirty'] ?? moments.values.map((m) => m.project)),
    );
    if (dirty.isNotEmpty) _schedule();
    for (final row in data['aliases']) {
      aliases.add((
        app: row['app'] as String,
        alias: row['alias'] as String,
        project: row['project'] as String,
      ));
    }
  }
  final File? file;
  File? get _workSwitch=>file==null?null:File('${file!.parent.path}/work-mode.enabled');
  bool workMode=false;
  final workProjects=<String>{};

  void setWorkMode(bool enabled){
    final flag=_workSwitch;
    if(enabled){
      flag?.createSync(recursive:true);
    }else if(flag!=null && flag.existsSync()){
      flag.deleteSync();
    }
    workMode=enabled;
    notifyListeners();
  }

  void setWorkProject(String name,bool work){
    if(work){workProjects.add(name);}else{workProjects.remove(name);}
    save();
  }

  bool mayPrompt(FollowUp step)=>workMode ||
    (!workProjects.contains(moments[step.source]?.project) && !workProjects.contains(moments[step.evidenceId]?.project));

  final links = <String, List<String>>{};
  void link(String candidate, Iterable<String> ids) {
    if (ids.isEmpty) return;
    links[candidate] = ids.toList();
    save();
  }

  final sources = <String, List<Moment>>{};
  final moments = <String, Moment>{};
  final aliases = <({String app, String alias, String project})>{};
  Iterable<Moment> get visible => moments.values.where((m) => !m.excluded);
  Iterable<Moment> between(DateTime start, DateTime end) => visible.where(
    (m) =>
        m.start.isBefore(end) &&
        (m.isNote ? !m.start.isBefore(start) : m.end.isAfter(start)),
  );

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

  final dirty = <String>{};
  final latest = <String, String>{};
  final repeated = <String>{};
  final goals = <String, String>{};
  final ignored = <String>{};
  final preferences = <String, String>{};
  final reviewed = <String, bool>{};
  Timer? _idle;

  void _schedule() {
    _idle?.cancel();
    _idle = Timer(const Duration(seconds: 30), organize);
  }

  void _invalidate(String project) {
    if (project.isEmpty) return;
    latest.remove(project);
    repeated.remove(project);
    dirty.add(project);
    _schedule();
  }

  void organize() {
    _idle?.cancel();
    if (dirty.isEmpty) return;
    for (final project in dirty) {
      final rows = visible.where((m) => m.project == project).toList()
        ..sort((a, b) => b.start.compareTo(a.start));
      final decision = rows
          .where((m) => m.decision && m.note.isNotEmpty)
          .firstOrNull;
      if (decision != null) latest[project] = decision.id;
      if (rows.map((m) => m.stamp.substring(0, 10)).toSet().length > 1) {
        repeated.add(project);
      } else {
        reviewed.remove(project);
      }
    }
    dirty.clear();
    save();
  }

  @override
  void dispose() {
    _idle?.cancel();
    super.dispose();
  }

  final steps = <String, FollowUp>{};
  void Function(Moment)? onProgress;

  bool eligible(FollowUp step, DateTime now) =>
      steps[step.source] == step &&
      mayPrompt(step) &&
      moments[step.source]?.excluded == false &&
      step.due(now);

  void forget(String id) {
    steps.remove(id);
    for (final step in steps.values) {
      if (step.evidenceId == id) step.clearEvidence();
    }
    ignored.remove(id);
    sources.remove(id);
    final old = moments.remove(id);
    if (old != null) _invalidate(old.project);
    // Candidate links contain only timestamps. A missing target is shown as unavailable.
    save();
  }

  void put(Moment m, {bool assess = true}) {
    final old = moments[m.id];
    if (old != null) _invalidate(old.project);
    if (m.excluded || old?.project != m.project) steps.remove(m.id);
    _invalidate(m.project);
    moments[m.id] = m;
    for (final step in steps.values) {
      if (step.evidenceId == m.id &&
          (m.excluded || old?.note != m.note || old?.project != m.project)) {
        step.clearEvidence();
      }
    }
    save();
    if (assess &&
        !m.excluded &&
        m.note.isNotEmpty &&
        (old?.note != m.note || old?.project != m.project)) {
      onProgress?.call(m);
    }
  }

  void save() {
    if (file != null) {
      file!.parent.createSync(recursive: true);
      final next = File('${file!.path}.new');
      next.writeAsStringSync(
        jsonEncode({
          'workProjects':workProjects.toList(),
          'steps': steps.values.toList(),
          'goals': goals,
          'ignored': ignored.toList(),
          'preferences': preferences,
          'reviewed': reviewed,
          'latest': latest,
          'repeated': repeated.toList(),
          'dirty': dirty.toList(),
          'links': links,
          'sources': sources,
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
