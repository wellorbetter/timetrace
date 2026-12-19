import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../memory/moment_editor.dart';
import '../memory/project_book.dart';
import '../review_flow/review_flow.dart';

class QuickNoteButton extends ConsumerWidget {
  const QuickNoteButton({super.key, this.day});
  final DateTime? day;
  @override
  Widget build(BuildContext context, WidgetRef ref) => IconButton(
    tooltip: '随手记一句',
    icon: const Icon(Icons.note_add_outlined),
    onPressed: () async {
      final book = ref.read(projectBookProvider);
      final seed = Moment.quick(noteInstant(day, DateTime.now()));
      await editMoment(context, book, seed);
      if (context.mounted && book.moments.containsKey(seed.id)) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('已保存，可在「项目与决定」中找回。')));
      }
    },
  );
}
