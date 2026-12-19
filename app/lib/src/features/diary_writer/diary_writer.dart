import 'dart:io';
import 'package:file_picker/file_picker.dart';
import '../screen_sources/screen_sources.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../browsing/providers/ai_connection_provider.dart';
import '../browsing/providers/diary_generation_provider.dart';
import '../memory/project_book.dart';

String localStory(List<Moment> rows) {
  final lines = <String>[];
  for (final m in rows) {
    final time = m.stamp.substring(11);
    final project = m.project.isEmpty ? '' : '在「${m.project}」中，';
    final text = m.note.isNotEmpty ? m.note : '使用了 ${m.app}';
    lines.add('$time  $project${m.decision ? "我决定" : ""}$text');
  }
  return lines.join('\n\n');
}

String abstractOutline(List<Moment> rows) {
  final projects = <String>[];
  return [
    '请用第一人称写简短中文回顾开头。只概括以下活动数量与节奏，保留项目代号，不推测具体内容或成效。',
    for (final m in rows)
      () {
        if (!projects.contains(m.project)) projects.add(m.project);
        final subject = m.project.isEmpty
            ? '未分类'
            : '项目${projects.indexOf(m.project) + 1}';
        return '$subject · ${m.isNote ? "笔记" : "活动"}${m.decision ? " · 有决定" : ""}';
      }(),
  ].join('\n');
}

String appendHandsetNote(String draft, String source) {
  final note = readShare(source);
  final day = note.at.toLocal().toString().substring(0, 10);
  return '$draft\n\n手机手记 · $day\n${note.text}'.trim();
}

class DiaryWriter extends ConsumerStatefulWidget {
  const DiaryWriter(this.rows, {super.key});
  final List<Moment> rows;
  @override
  ConsumerState<DiaryWriter> createState() => _WriterState();
}

class _WriterState extends ConsumerState<DiaryWriter> {
  late final draft = TextEditingController(text: localStory(widget.rows));
  bool busy = false, generated = false;
  String? notice;
  @override
  void dispose() {
    draft.dispose();
    super.dispose();
  }

  Future<void> importNote() async {
    final selection = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    final path = selection?.files.single.path;
    if (path == null || !mounted) return;
    try {
      final content = await File(path).readAsString();
      if (!mounted) return;
      draft.text = appendHandsetNote(draft.text, content);
      setState(() => notice = '已加入本地原稿，请核对日期和内容。');
    } on Exception {
      if (mounted) setState(() => notice = '无法读取手记，请选择手机导出的 JSON 文件。');
    }
  }

  Future<void> generate() async {
    if (!ref.read(aiEnabledProvider) || ref.read(deepSeekKeyProvider).isEmpty) {
      setState(() => notice = '尚未配置 AI，可直接使用本机草稿。');
      return;
    }
    final summary = abstractOutline(widget.rows);
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('仅发送以下提纲至 DeepSeek？'),
        content: SingleChildScrollView(child: Text(summary)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('发送提纲'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    setState(() {
      busy = true;
      notice = null;
    });
    try {
      final result = await ref.read(diaryRequesterProvider)(
        key: ref.read(deepSeekKeyProvider),
        model: ref.read(deepSeekModelProvider),
        summary: summary,
      );
      if (!mounted) return;
      draft.text = '$result\n\n${draft.text}';
      generated = true;
      notice = '开头由 AI 生成，保留前请核对。下方原文仅在本机拼接。';
    } on Exception {
      notice = '生成未完成，原稿仍在。';
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('写成日记'),
    content: SizedBox(
      width: 520,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('先在本机按时间整理。可以改写，也可以只发送匿名提纲生成开头。'),
            TextField(
              controller: draft,
              readOnly: busy,
              minLines: 5,
              maxLines: 12,
              onChanged: (_) => setState(() {}),
            ),
            TextButton.icon(
              onPressed: busy ? null : importNote,
              icon: const Icon(Icons.route_outlined),
              label: const Text('加入足迹或手机手记'),
            ),
            if (busy) const LinearProgressIndicator(),
            if (notice != null) Text(notice!),
            TextButton(
              onPressed: busy || generated ? null : generate,
              child: const Text('预览 AI 提纲'),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: busy || draft.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, (
                text: draft.text.trim(),
                generated: generated,
              )),
        child: const Text('保留此候选'),
      ),
    ],
  );
}
