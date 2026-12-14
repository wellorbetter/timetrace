import 'package:flutter/material.dart';
import '../memory/project_book.dart';

Iterable<String> preferenceAnswers(ProjectBook book, String query) sync* {
  final key = query
      .replaceAll(RegExp('我的|我|有哪些|什么|偏好|常用项目|是|的|[?？ ]'), '')
      .toLowerCase();
  for (final entry in book.preferences.entries) {
    if (entry.key.toLowerCase().contains(key)) {
      yield '${entry.key} · ${entry.value}';
    }
  }
  for (final name in book.repeated) {
    if (book.reviewed[name] == true && name.toLowerCase().contains(key)) {
      yield '常用项目 · $name';
    }
  }
}

class PreferencesButton extends StatelessWidget {
  const PreferencesButton(this.book, {super.key});
  final ProjectBook book;
  @override
  Widget build(BuildContext context) => TextButton.icon(
    icon: const Icon(Icons.tune),
    label: const Text('常用与偏好'),
    onPressed: () => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('常用与偏好'),
        content: SizedBox(
          width: 440,
          height: 390,
          child: ListenableBuilder(
            listenable: book,
            builder: (context, _) => ListView(
              children: [
                const Text('同一项目有多天记录时，可以确认它是否排在七天回顾前面。'),
                for (final name in book.repeated)
                  ListTile(
                    title: Text(name),
                    subtitle: Text(switch (book.reviewed[name]) {
                      true => '常用项目',
                      false => '已忽略',
                      null => '待确认',
                    }),
                    trailing: book.reviewed[name] == null
                        ? Wrap(
                            children: [
                              for (final answer in [true, false])
                                TextButton(
                                  onPressed: () {
                                    book.reviewed[name] = answer;
                                    book.save();
                                  },
                                  child: Text(answer ? '确认' : '忽略'),
                                ),
                            ],
                          )
                        : TextButton(
                            onPressed: () {
                              book.reviewed.remove(name);
                              book.save();
                            },
                            child: Text(book.reviewed[name]! ? '取消常用' : '恢复候选'),
                          ),
                  ),
                const Divider(),
                const Text('手写偏好只保存在本机，可在「问记忆」中查看。'),
                for (final item in book.preferences.entries)
                  ListTile(
                    title: Text(item.key),
                    subtitle: Text(item.value),
                    onTap: () => _edit(context, item.key),
                    trailing: TextButton(
                      onPressed: () {
                        book.preferences.remove(item.key);
                        book.save();
                      },
                      child: const Text('忘记'),
                    ),
                  ),
                TextButton(
                  onPressed: () => _edit(context, null),
                  child: const Text('写下偏好'),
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
        ],
      ),
    ),
  );
  void _edit(BuildContext context, String? key) {
    var title = key ?? '', value = book.preferences[key] ?? '';
    showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('本机偏好'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: title,
                  readOnly: key != null,
                  onChanged: (v) => update(() => title = v.trim()),
                  decoration: const InputDecoration(labelText: '主题，例如「阅读」'),
                ),
                TextFormField(
                  initialValue: value,
                  onChanged: (v) => update(() => value = v.trim()),
                  decoration: const InputDecoration(labelText: '偏好，例如「先看摘要」'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed:
                  title.isEmpty ||
                      value.isEmpty ||
                      key == null && book.preferences.containsKey(title)
                  ? null
                  : () {
                      book.preferences[title] = value;
                      book.save();
                      Navigator.pop(context);
                    },
              child: Text(
                key == null && book.preferences.containsKey(title)
                    ? '主题已存在'
                    : '保存',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
