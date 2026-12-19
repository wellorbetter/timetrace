import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../browsing/presentation/date_range_control.dart';
import '../browsing/providers/accounting_snapshot_provider.dart';
import '../browsing/providers/browsing_provider.dart';
import '../memory/event_diary.dart';
import '../memory/follow_controls.dart';
import '../memory/moment_editor.dart';
import '../memory/project_book.dart';
import '../memory/recall.dart';
import '../quick_note/quick_note.dart';
import '../first_visit/first_visit.dart';
import '../project_memory/project_memory.dart';
import '../people_history/people_history.dart';
import '../work_mode/work_mode.dart';
import '../activity_events/activity_events.dart';
import '../privacy_cleanup/privacy_cleanup.dart';
import '../review_flow/review_flow.dart';
import '../daily_review/daily_review.dart';
import '../device_transfer/device_transfer.dart';
import '../preferences/preferences.dart';
import '../project_recognition/project_recognition.dart';
import '../memory_questions/memory_questions.dart';

enum HistoryLayer { apps, memory }

final historyLayerProvider =
    NotifierProvider<HistoryLayerNotifier, HistoryLayer>(
      HistoryLayerNotifier.new,
    );

class HistoryLayerNotifier extends Notifier<HistoryLayer> {
  @override
  HistoryLayer build() => HistoryLayer.apps;
  void select(HistoryLayer layer) => state = layer;
}

class HistorySwitch extends ConsumerWidget {
  const HistorySwitch({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(historyLayerProvider);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact =
            constraints.maxWidth < MediaQuery.textScalerOf(context).scale(312);
        return Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final layer in HistoryLayer.values)
              if (compact)
                IconButton(
                  key: ValueKey(layer),
                  tooltip: layer == HistoryLayer.apps ? '应用' : '记忆',
                  isSelected: current == layer,
                  style: current == layer
                      ? IconButton.styleFrom(
                          backgroundColor: Theme.of(
                            context,
                          ).colorScheme.secondaryContainer,
                        )
                      : null,
                  icon: Icon(
                    layer == HistoryLayer.apps
                        ? Icons.apps_rounded
                        : Icons.auto_stories_outlined,
                  ),
                  onPressed: () =>
                      ref.read(historyLayerProvider.notifier).select(layer),
                )
              else
                ChoiceChip(
                  key: ValueKey(layer),
                  showCheckmark: false,
                  avatar: Icon(
                    layer == HistoryLayer.apps
                        ? Icons.apps_rounded
                        : Icons.auto_stories_outlined,
                    size: 17,
                  ),
                  selected: current == layer,
                  label: Text(layer == HistoryLayer.apps ? '应用' : '记忆'),
                  onSelected: (_) =>
                      ref.read(historyLayerProvider.notifier).select(layer),
                ),
            if (compact)
              IconButton(
                tooltip: '每日回顾',
                onPressed: () => openDailyReview(context, ref),
                icon: const Icon(Icons.today_outlined),
              )
            else
              TextButton.icon(
                onPressed: () => openDailyReview(context, ref),
                icon: const Icon(Icons.today_outlined, size: 18),
                label: const Text('每日回顾'),
              ),
          ],
        );
      },
    );
  }
}

class MemoryHistory extends ConsumerWidget {
  const MemoryHistory({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selection = ref.watch(dashboardRangeProvider);
    final controller = ref.read(dashboardRangeProvider.notifier);
    final now = ref.read(browsingClockProvider)();
    final selectedDay = selectedReviewDay(selection, now);
    final book = ref.watch(projectBookProvider);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: ListView(
            key: const PageStorageKey('memory-history'),
            padding: const EdgeInsets.all(16),
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const HistorySwitch(),
                  DateRangeControl(
                    selection: selection,
                    onDay: controller.selectDay,
                    onRange: controller.select,
                  ),
                ],
              ),
              const Divider(height: 24),
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (selectedDay != null && dayKey(selectedDay) != dayKey(now))
                    TextButton(
                      onPressed: () => showDialog<void>(context: context, builder: (_) => DailyReview(selectedDay)),
                      child: const Text('回顾当天'),
                    ),
                  QuickNoteButton(day: selectedDay),
                  AskButton(book),
                  ProjectArchive(book),
                  WorkModeButton(book),
                  TextButton.icon(
                    onPressed: () => openPeople(context),
                    icon: const Icon(Icons.people_outline),
                    label: const Text('人物与记忆'),
                  ),
                  const RecallButton(),
                  TextButton.icon(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => SimpleDialog(title: const Text('管理记忆'), children: [
                        PreferencesButton(book), TransferButton(book), CleanupButton(book),
                      ]),
                    ),
                    icon: const Icon(Icons.tune),
                    label: const Text('管理'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FirstVisit(book),
              if (selection.range == DateRange.today) ProjectMemory(book,now),
              ActivityEvents(book),
              ProjectSuggestions(book),
              MemoryDays(book, selection, ref.read(browsingClockProvider)()),
            ],
          ),
        ),
      ),
    );
  }
}

class MemoryDays extends StatelessWidget {
  const MemoryDays(this.book, this.selection, this.now, {super.key});
  final ProjectBook book;
  final DateRangeSelection selection;
  final DateTime now;
  @override
  Widget build(BuildContext context) {
    final range = accountingQueryFor(selection, now);
    final start = DateTime.parse(range.startUtc),
        end = DateTime.parse(range.endUtc);
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: book,
      builder: (context, _) {
        final rows = EventDiary(book, start, end).rows.reversed;
        if (rows.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(child: Text('这段时间还没有记忆。可以随手记一句，或在应用活动上标注项目。')),
          );
        }
        final days = <String, List<Moment>>{};
        for (final row in rows) {
          final date = (row.start.isBefore(start) ? start : row.start)
              .toLocal();
          (days[date.toString().substring(0, 10)] ??= []).add(row);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final day in days.entries) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  '${day.key}　·　${day.value.length} 条',
                  style: theme.textTheme.titleSmall,
                ),
              ),
              for (final row in day.value)
                Card(
                  key: ValueKey(row.id),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                row.project.isEmpty ? '未归类' : row.project,
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                            IconButton(
                              tooltip: '查看或修改来源',
                              onPressed: () => editMoment(context, book, row),
                              icon: const Icon(Icons.edit_outlined, size: 18),
                            ),
                          ],
                        ),
                        Text(
                          '${row.stamp} · ${row.isNote ? "随手记" : row.app}${row.decision ? " · 明确决定" : ""}',
                          style: theme.textTheme.bodySmall,
                        ),
                        if (row.note.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: SelectableText(row.note),
                          ),
                        if (book.sources[row.id] case final List<Moment> sources)
                          ExpansionTile(title: Text('查看 ${sources.length} 段依据'),children:[
                            for(final m in sources) ListTile(title:Text('${m.stamp} – ${m.end.toLocal().toString().substring(11,16)} · ${m.app}')),
                          ]),
                        if (row.project.isNotEmpty) FollowControls(book, row),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}
