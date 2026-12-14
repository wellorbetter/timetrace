import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/bridge/api_provider.dart';
import '../../core/preferences/ui_preferences_controller.dart';
import '../browsing/domain/diary_candidate.dart';
import '../browsing/domain/local_recap.dart';
import '../browsing/models/browsing_state.dart';
import '../browsing/providers/accounting_snapshot_provider.dart';
import '../browsing/providers/diary_generation_provider.dart';
import '../dashboard/providers/dashboard_provider.dart'
    show projectAccountingSnapshot;
import '../memory/event_diary.dart';
import '../memory_finder/memory_finder.dart';
import '../diary_writer/diary_writer.dart';
import '../memory/moment_editor.dart';
import '../memory/project_book.dart';
import '../quick_note/quick_note.dart';

String dayKey(DateTime day) => day.toLocal().toString().substring(0, 10);

class ReviewTime {
  const ReviewTime({this.minutes, this.handled, this.deferred});
  final int? minutes;
  final DateTime? deferred;
  final String? handled;
  bool due(DateTime now) =>
      minutes != null &&
      handled != dayKey(now) &&
      !(deferred?.isAfter(now) ?? false) &&
      now.hour * 60 + now.minute >= minutes!;
  DateTime nextChange(DateTime now) {
    if (deferred?.isAfter(now) ?? false) return deferred!;
    final today = DateTime(now.year, now.month, now.day, 0, minutes ?? 0);
    return today.isAfter(now) && handled != dayKey(now)
        ? today
        : DateTime(now.year, now.month, now.day + 1);
  }
}

final reviewTimeProvider = NotifierProvider<ReviewClock, ReviewTime>(
  ReviewClock.new,
);

class ReviewClock extends Notifier<ReviewTime> {
  @override
  ReviewTime build() {
    final prefs = ref.read(uiPreferencesControllerProvider.notifier).read();
    final minutes = prefs['dailyReviewMinutes'];
    return ReviewTime(
      minutes: minutes is int && minutes >= 0 && minutes < 1440
          ? minutes
          : null,
      handled: prefs['dailyReviewHandled'] as String?,
      deferred: DateTime.tryParse(
        prefs['dailyReviewDeferred'] as String? ?? '',
      ),
    );
  }

  void save(ReviewTime next) {
    state = next;
    ref.read(uiPreferencesControllerProvider.notifier).patch('dailyReview', {
      'dailyReviewMinutes': next.minutes,
      'dailyReviewHandled': next.handled,
      'dailyReviewDeferred': next.deferred?.toIso8601String(),
    });
  }

  void snooze(DateTime now) {
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final later = now.add(const Duration(minutes: 15));
    if (later.isBefore(tomorrow)) {
      save(ReviewTime(minutes: state.minutes, deferred: later));
    } else {
      skip(now);
    }
  }

  void skip(DateTime now) =>
      save(ReviewTime(minutes: state.minutes, handled: dayKey(now)));
}

class DailyInvitation extends ConsumerStatefulWidget {
  const DailyInvitation({super.key});
  @override
  ConsumerState<DailyInvitation> createState() => _InvitationState();
}

class _InvitationState extends ConsumerState<DailyInvitation>
    with WidgetsBindingObserver {
  Timer? timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(() {});
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    timer?.cancel();
    final policy = ref.watch(reviewTimeProvider);
    if (policy.minutes == null) return const SizedBox.shrink();
    final now = ref.read(browsingClockProvider)();
    timer = Timer(policy.nextChange(now).difference(now), () {
      if (mounted) setState(() {});
    });
    if (!policy.due(now)) return const SizedBox.shrink();
    return Material(
      color: Theme.of(context).colorScheme.secondaryContainer,
      child: Row(
        children: [
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              '今天有什么值得记下？',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton(
            onPressed: () => openDailyReview(context, ref),
            child: const Text('回顾今天'),
          ),
          IconButton(
            tooltip: '十五分钟后提醒',
            onPressed: () => ref
                .read(reviewTimeProvider.notifier)
                .snooze(ref.read(browsingClockProvider)()),
            icon: const Icon(Icons.snooze),
          ),
          IconButton(
            tooltip: '今天跳过',
            onPressed: () => ref.read(reviewTimeProvider.notifier).skip(now),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }
}

Future<void> openDailyReview(BuildContext context, WidgetRef ref) async {
  final now = ref.read(browsingClockProvider)();
  await showDialog<void>(context: context, builder: (_) => DailyReview(now));
}

final daySummaryProvider = FutureProvider.autoDispose.family<String, DateTime>((
  ref,
  day,
) async {
  final query = accountingQueryFor(
    DateRangeSelection(DateRange.custom, day: day),
    day,
  );
  final snapshot = await ref
      .read(apiProvider)
      .getAccountingSnapshot(range: query.range, asOf: query.asOf);
  return localRecap(projectAccountingSnapshot(snapshot));
});

class DailyReview extends ConsumerWidget {
  const DailyReview(this.day, {super.key});
  final DateTime day;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final policy = ref.watch(reviewTimeProvider);
    final clock = ref.read(reviewTimeProvider.notifier);
    final summary = ref.watch(daySummaryProvider(day));
    final book = ref.watch(projectBookProvider);
    final start = DateTime(day.year, day.month, day.day);
    final end = DateTime(day.year, day.month, day.day + 1);
    final minutes = policy.minutes;
    final today = dayKey(day) == dayKey(ref.read(browsingClockProvider)());
    return ListenableBuilder(
      listenable: book,
      builder: (context, _) {
        final events = EventDiary(book, start, end);
        final content = events.compose(summary.value ?? '').trim();
        void retain(String text, DiaryCandidateSource type) {
          final candidate = ref
              .read(diaryCandidatesProvider.notifier)
              .add(
                source: type,
                startUtc: start.toUtc().toIso8601String(),
                endUtc: end.toUtc().toIso8601String(),
                saveDate: dayKey(day),
                content: text,
              );
          book.link(candidate.id, events.rows.map((m) => m.id));
          if (today) clock.skip(day);
          Navigator.pop(context);
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('已放入日记候选，确认后再保存为日记。')));
        }

        return AlertDialog(
          title: Text('每日回顾 · ${dayKey(day)}'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (today) EvidencePanel(book, agenda: true),
                  if (today)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('每日邀请我回顾'),
                      subtitle: const Text('仅在应用内提示，不自动发送或写入日记。'),
                      value: minutes != null,
                      onChanged: (on) => clock.save(
                        ReviewTime(
                          minutes: on ? 21 * 60 : null,
                          handled: policy.handled,
                        ),
                      ),
                    ),
                  if (today && minutes != null)
                    TextButton(
                      onPressed: () async {
                        final time = await showTimePicker(
                          context: context,
                          initialTime: TimeOfDay(
                            hour: minutes ~/ 60,
                            minute: minutes % 60,
                          ),
                        );
                        if (context.mounted && time != null) {
                          clock.save(
                            ReviewTime(
                              minutes: time.hour * 60 + time.minute,
                              handled: policy.handled,
                            ),
                          );
                        }
                      },
                      child: Text(
                        '每天 ${TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60).format(context)} · 修改时间',
                      ),
                    ),
                  const Divider(),
                  if (summary.isLoading) const LinearProgressIndicator(),
                  if (summary.hasError) const Text('当日应用统计暂不可用，仍可查看本地笔记。'),
                  if (!events.hasExclusions && summary.value != null)
                    Text(summary.value!.replaceAll('**', '')),
                  if (events.hasExclusions) const Text('有已排除时段，省略整日应用汇总。'),
                  const SizedBox(height: 12),
                  Text(
                    '当日记忆 · ${events.rows.length}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  for (final m in events.rows)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(m.note.isEmpty ? m.app : m.note),
                      subtitle: Text('${m.stamp} · ${m.project}'),
                      onTap: () => editMoment(context, book, m),
                    ),
                  if (events.rows.isEmpty) const Text('还没有补充。留下一句当天的决定吧。'),
                  if (events.rows.isNotEmpty)
                    TextButton.icon(
                      onPressed: () async {
                        final draft =
                            await showDialog<({String text, bool generated})>(
                              context: context,
                              builder: (_) => DiaryWriter(events.rows),
                            );
                        if (draft != null && context.mounted) {
                          retain(
                            draft.text,
                            draft.generated
                                ? DiaryCandidateSource.ai
                                : DiaryCandidateSource.local,
                          );
                        }
                      },
                      icon: const Icon(Icons.edit_note),
                      label: const Text('写成日记'),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: QuickNoteButton(day: day),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('关闭'),
            ),
            FilledButton(
              onPressed:
                  summary.isLoading ||
                      content.isEmpty ||
                      events.hasExclusions && events.rows.isEmpty
                  ? null
                  : () => retain(content, DiaryCandidateSource.local),
              child: const Text('保留为日记候选'),
            ),
          ],
        );
      },
    );
  }
}
