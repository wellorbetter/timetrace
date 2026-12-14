import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../bridge/accounting.dart';
import '../browsing/providers/feed_projection_provider.dart';
import '../feedback/feedback.dart';
import 'follow_controls.dart';
import 'follow_up.dart';
import 'moment_editor.dart';
import 'project_book.dart';

List<Moment> resumeProject(ProjectBook book, String? project, DateTime now) => [
  for (final step in book.steps.values)
    if ((step.trigger == Trigger.project ||
            step.phase == ProgressPhase.suggestion) &&
        book.eligible(step, now) &&
        (book.moments[step.source]!.project == project ||
            (project == null && step.phase == ProgressPhase.suggestion)))
      book.moments[step.source]!,
];

class ResumeStrip extends ConsumerStatefulWidget {
  const ResumeStrip({super.key});
  @override
  ConsumerState<ResumeStrip> createState() => _ResumeState();
}

class _ResumeState extends ConsumerState<ResumeStrip> {
  String? manual;
  Timer? wake;
  @override
  void dispose() {
    wake?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final book = ref.watch(projectBookProvider);
    return ListenableBuilder(
      listenable: book,
      builder: (context, _) => Consumer(
        builder: (context, ref, _) {
          wake?.cancel();
          final now = DateTime.now();
          final active = book.steps.values
              .where(
                (s) => book.mayPrompt(s) && s.status == FollowStatus.active && s.until.isAfter(now),
              )
              .toList();
          if (active.isEmpty) return const SizedBox.shrink();
          final deadlines = [
            for (final s in active) ...[
              s.until,
              if (s.later?.isAfter(now) ?? false) s.later!,
            ],
          ]..sort();
          wake = Timer(deadlines.first.difference(now), () {
            if (mounted) setState(() {});
          });
          final projects = book.visible
              .map((m) => m.project)
              .where((p) => p.isNotEmpty && (book.workMode || !book.workProjects.contains(p)))
              .toSet();
          final current = book.aliases.isEmpty
              ? null
              : ref
                    .watch(feedProjectionProvider)
                    .currentProjection
                    ?.allFragments
                    .lastOrNull;
          final recent =
              current != null &&
              current.state == AccountingStateDto.active &&
              now.difference(current.visibleEndUtc).abs() <
                  const Duration(minutes: 2);
          final auto = recent
              ? book.match(
                  current.appDisplayName ?? '',
                  current.windowDisplayName ?? '',
                )
              : null;
          final selected = projects.contains(manual) ? manual :
              (!book.workMode && book.workProjects.contains(auto) ? null : auto);
          final rows = resumeProject(book, selected, now);
          return ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .32,
            ),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: PopupMenuButton<String>(
                    onSelected: (p) =>
                        setState(() => manual = p.isEmpty ? null : p),
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: '',
                        child: Text('按已授权的窗口别名匹配'),
                      ),
                      for (final p in projects)
                        PopupMenuItem(value: p, child: Text(p)),
                    ],
                    child: Chip(
                      avatar: const Icon(Icons.history_rounded),
                      label: Text(selected ?? '选择项目，接上上次'),
                      deleteIcon: const Icon(Icons.arrow_drop_down),
                      onDeleted: manual == null
                          ? null
                          : () => setState(() => manual = null),
                    ),
                  ),
                ),
                for (final m in rows)
                  Card(
                    key: ValueKey(book.steps[m.id]!.id),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '${manual == null ? "本机别名匹配" : "已选择项目"} · ${m.project}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          if (book.moments[book.latest[m.project]]
                              case final Moment latest when latest.id != m.id)
                            Text('最新决定 · ${latest.note}'),
                          TextButton(
                            onPressed: () => editMoment(context, book, m),
                            child: Text('${m.stamp} · ${m.note}'),
                          ),
                          if (book.steps[m.id]!.phase ==
                                  ProgressPhase.suggestion &&
                              book.moments[book.steps[m.id]!.evidenceId] !=
                                  null)
                            TextButton(
                              onPressed: () => editMoment(
                                context,
                                book,
                                book.moments[book.steps[m.id]!.evidenceId]!,
                              ),
                              child: const Text('导入后仍有两份，建议复查去重逻辑 · 查看依据'),
                            ),
                          FollowControls(book, m),
                          ReminderFeedback(book, book.steps[m.id]!),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
