import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../people_vault/people_vault.dart';
import '../people_trail/people_trail.dart';
import '../local_jev/local_jev.dart';
import '../memory_import/memory_import.dart';
import '../work_mode/work_mode.dart';
import '../memory_inbox/memory_inbox.dart';
import '../screen_sources/screen_sources.dart';

Future<void> openPeople(BuildContext context, {bool initialize = false}) async {
  final PeopleVault vault;
  try {
    vault = PeopleVault.open();
  } on Exception {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('人物库暂时无法打开')));
    return;
  }
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => PeopleHistory(vault, initialize: initialize),
    ),
  );
}

class PeopleHistory extends StatefulWidget {
  const PeopleHistory(this.vault, {super.key, this.initialize = false});
  final bool initialize;
  final PeopleVault vault;
  @override
  State<PeopleHistory> createState() => _PeopleHistoryState();
}

class _PeopleHistoryState extends State<PeopleHistory> {
  PeopleVault get v => widget.vault;
  final pending = <Candidate>[];
  late final inbox = MemoryInbox(v);
  final judge = LocalJev();
  ScreenSession? session;
  Timer? timer;
  bool model = false, openOnly = false, work = false;
  int? chosen;
  String filter = '';
  final search = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.initialize) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) openImport();
      });
    }
  }

  Future<void> openImport() async {
    if (session != null) setState(stop);
    final target = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => MemoryImport(v, onImported: (value) => work = value),
      ),
    );
    if (!mounted) return;
    setState(() {
      if (target != null) {
        chosen = target;
        search.clear();
        filter = '';
        openOnly = false;
      }
    });
  }

  void stop() {
    timer?.cancel();
    session?.stop();
    session = null;
  }

  @override
  void dispose() {
    stop();
    search.dispose();
    v.close();
    super.dispose();
  }

  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<List<String>?> fields(
    String title,
    Map<String, String> values, {
    String save = '保存',
    String? detail,
    bool requiredFirst = true,
  }) async {
    final edits = values.values.toList();
    final labels = values.keys.toList();
    return showDialog<List<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (detail != null) Text(detail),
                  for (int i = 0; i < edits.length; i++)
                    TextFormField(
                      key: ValueKey(labels[i]),
                      initialValue: edits[i],
                      decoration: InputDecoration(labelText: labels[i]),
                      maxLines: null,
                      onChanged: (s) => refresh(() => edits[i] = s.trim()),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed:
                  edits.isNotEmpty && edits.first.isEmpty && requiredFirst
                  ? null
                  : () => Navigator.pop(ctx, edits),
              child: Text(save),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> person([Map<String, dynamic>? p]) async {
    final result = await fields(p == null ? '新建人物' : '编辑人物', {
      '称呼': p?['name'] ?? '',
      '别名': p?['alias'] ?? '',
      '关系': p?['relation'] ?? '',
      '我的看法': p?['note'] ?? '',
    });
    if (!mounted || result == null) return;
    setState(() {
      chosen = v.person(
        result[0],
        id: p?['id'],
        alias: result[1],
        relation: result[2],
        note: result[3],
      );
      search.clear();
      filter = '';
      openOnly = false;
    });
  }

  Future<void> review(Candidate c) async {
    final people = v.people();
    if (people.isEmpty) {
      message('请先新建人物');
      return;
    }
    int? id = c.source.app == '手记' ? chosen : null;
    int? replaces;
    var owner = c.owner;
    DateTime? due = c.due;
    bool forWork = work;
    var summary = c.summary;
    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) {
          final previous = id == null
              ? []
              : v.timeline(id!, history: false, work: forWork);
          return AlertDialog(
            title: const Text('核对记忆'),
            content: SizedBox(
              width: 500,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${c.source.app} · ${c.source.at.toLocal()}'),
                    const SizedBox(height: 8),
                    SelectableText(c.source.text),
                    DropdownButton<int>(
                      isExpanded: true,
                      hint: const Text('选择人物'),
                      value: id,
                      items: [
                        for (final p in people)
                          DropdownMenuItem<int>(
                            value: p['id'],
                            child: Text(
                              '${p['name']} · ${p['relation']} #${p['id']}',
                            ),
                          ),
                      ],
                      onChanged: (value) => refresh(() {
                        id = value;
                        replaces = null;
                      }),
                    ),
                    TextFormField(
                      initialValue: summary,
                      maxLines: null,
                      decoration: const InputDecoration(labelText: '摘要'),
                      onChanged: (s) => refresh(() => summary = s.trim()),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('工作记录'),
                      value: forWork,
                      onChanged: (value) => refresh(() {
                        forWork = value!;
                        replaces = null;
                      }),
                    ),
                    ActionFields(
                      owner,
                      due,
                      (value, when) => refresh(() {
                        owner = value;
                        due = when;
                      }),
                    ),
                    if (c.action == Suggestion.update)
                      const Text('如需更新旧约定，请选择下方要替代的记录。'),
                    if (previous.isNotEmpty)
                      DropdownButton<int>(
                        isExpanded: true,
                        value: replaces ?? 0,
                        items: [
                          const DropdownMenuItem(value: 0, child: Text('独立记录')),
                          for (final e in previous)
                            DropdownMenuItem<int>(
                              value: e['id'],
                              child: Text(
                                '替代 #${e['id']} · ${e['summary']}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (value) =>
                            refresh(() => replaces = value == 0 ? null : value),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(pending.contains(c) ? '取消' : '稍后核对'),
              ),
              FilledButton(
                onPressed: id == null || summary.isEmpty
                    ? null
                    : () => Navigator.pop(ctx, true),
                child: const Text('确认保存'),
              ),
            ],
          );
        },
      ),
    );
    if (!mounted || save != true) return;
    if (!v.save(
      id!,
      c.source,
      summary,
      owner: owner,
      due: due,
      replaces: replaces,
      work: forWork,
    )) {
      message('该来源已经保存');
    }
    setState(() {
      chosen = id;
      work = forWork;
      pending.remove(c);
      search.clear();
      filter = '';
      openOnly = false;
    });
  }

  Future<void> add(SourceText item) async {
    if (v.contains(item.key) || pending.any((c) => c.source.key == item.key)) {
      message('已收到这条记录');
      return;
    }
    inbox.keep(item, work);
    final candidate = await judge.judge(item, model: model);
    if (!mounted) return;
    // An intentional share always gets a review, even if classified as noise.
    final c =
        candidate ??
        Candidate(
          item,
          String.fromCharCodes(item.text.runes.take(96)),
          Suggestion.record,
        );
    setState(() {});
    await review(c);
  }

  Future<void> importShare() async {
    final file = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    final path = file?.files.single.path;
    if (!mounted || path == null) return;
    try {
      final item = readShare(await File(path).readAsString());
      if (mounted) await add(item);
    } on Exception {
      if (mounted) message('无法读取手机交接文件');
    }
  }

  Future<void> poll(ScreenSession active) async {
    try {
      final frames = await active.poll(DateTime.now());
      for (final frame in frames) {
        if (!mounted || session != active) return;
        if (v.contains(frame.key) ||
            pending.any((c) => c.source.key == frame.key)) {
          continue;
        }
        final c = await judge.judge(frame, model: model);
        if (!mounted || session != active) return;
        if (c != null) setState(() => pending.add(c));
      }
      if (mounted && session == active) {
        timer = Timer(const Duration(seconds: 15), () => poll(active));
      }
    } on Exception {
      if (!mounted || session != active) return;
      setState(stop);
      message('本机 Screenpipe 不可用，订阅已停止');
    }
  }

  Future<void> toggle() async {
    if (session != null) {
      setState(stop);
      return;
    }
    final r = await fields(
      '订阅本机 Screenpipe',
      {'应用全名': ''},
      save: '开始订阅',
      detail: '仅接收接下来这个应用的 OCR。关闭人物簿将丢弃待核对内容并结束订阅。请在 Screenpipe 单独管理录制和留存。',
    );
    if (!mounted || r == null) return;
    final next = ScreenSession(
      r.first,
      DateTime.now(),
      token: Platform.environment['SCREENPIPE_API_KEY'] ?? '',
    );
    setState(() => session = next);
    await poll(next);
  }

  @override
  Widget build(BuildContext context) {
    final people = v.people();
    final p = people.where((p) => p['id'] == chosen).firstOrNull;
    final me = v.settings;
    final saved = inbox.saved(work);
    final imports = inbox.imported(work);
    final permissions = v.permissions;
    final rows = p == null
        ? []
        : v.timeline(chosen!, query: filter, pending: openOnly, work: work);
    return Scaffold(
      appBar: AppBar(title: const Text('人物与记忆')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 850),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: () => person(),
                    icon: const Icon(Icons.person_add_outlined),
                    label: const Text('新建人物'),
                  ),
                  OutlinedButton(
                    onPressed: () async {
                      final r = await fields('我的资料', {
                        '自我画像': me['profile'],
                        '当前目标': me['goals'],
                      }, requiredFirst: false);
                      if (mounted && r != null) {
                        setState(() => v.describe(r[0], r[1]));
                      }
                    },
                    child: const Text('我的资料'),
                  ),
                  OutlinedButton(
                    onPressed: () async {
                      final r = await fields('新增原文', {'文字': ''}, save: '核对');
                      if (mounted && r != null) {
                        final now = DateTime.now();
                        await add(
                          SourceText(
                            'note:${now.microsecondsSinceEpoch}',
                            '手记',
                            now,
                            r.first,
                          ),
                        );
                      }
                    },
                    child: const Text('手动记下'),
                  ),
                  OutlinedButton(
                    onPressed: openImport,
                    child: const Text('初始化记忆'),
                  ),
                  OutlinedButton(
                    onPressed: importShare,
                    child: const Text('导入手机记录'),
                  ),
                  OutlinedButton(
                    onPressed: toggle,
                    child: Text(
                      session == null ? '接收屏幕文字' : '停止接收 · ${session!.app}',
                    ),
                  ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('本机小模型 · ${judge.calls}/${judge.budget}'),
                subtitle: const Text('把候选文字交给本机 Ollama，关闭后只使用规则。'),
                value: model,
                onChanged: (on) => setState(() => model = on),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('允许本机助手和查询 Skill 读取'),
                subtitle: const Text('包括人物、目标和原文。仅向信任的本机工具授权。'),
                value: me['enabled'] == 1,
                onChanged: (on) => setState(() => v.allowQueries(on)),
              ),
              if (me['enabled'] == 1)
                ExpansionTile(
                  title: const Text('助手的本机工具与生活提醒'),
                  children: [
                    SwitchListTile(
                      title: const Text('允许本机模型规划查询'),
                      subtitle: const Text(
                        '将本次问题和受限的工具说明交给本机 Ollama，不传人物库或原文。',
                      ),
                      value: permissions['local_planning'] == 1,
                      onChanged: (on) => setState(() => v.allowPlanning(on)),
                    ),
                    SwitchListTile(
                      title: const Text('允许生活待办提醒'),
                      subtitle: const Text('只提示已确认的本人事项。工作提醒仍受工作模式控制。'),
                      value: permissions['personal_nudges'] == 1,
                      onChanged: (on) =>
                          setState(() => v.allowPersonalNudges(on)),
                    ),
                  ],
                ),
              if (saved.isNotEmpty || imports.isNotEmpty) ...[
                Text(
                  '${work ? "工作" : "生活"}收件箱 · 稍后核对',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final row in saved)
                  ListTile(
                    title: Text(
                      row['raw'],
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: const Text('已在本机暂存，未加入人物簿'),
                    onTap: () async {
                      final item = MemoryInbox.source(row);
                      final suggestion = await judge.judge(item, model: model);
                      if (mounted) {
                        await review(suggestion ?? LocalJev.offline(item));
                      }
                    },
                    trailing: IconButton(
                      tooltip: '丢弃暂存',
                      icon: const Icon(Icons.close),
                      onPressed: () =>
                          setState(() => inbox.discard(row['source'])),
                    ),
                  ),
                for (final row in imports)
                  ListTile(
                    title: Text(
                      row['summary'],
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text('${row["name"]} · 核对是否需要跟进'),
                    onTap: () async {
                      await reviewAction(
                        context,
                        v,
                        row,
                        judge,
                        model: model,
                        imported: true,
                      );
                      if (mounted) setState(() {});
                    },
                    trailing: IconButton(
                      tooltip: '跳过建议，保留原文',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => inbox.dismiss(row['id'])),
                    ),
                  ),
              ],
              if (pending.isNotEmpty) ...[
                Text(
                  '屏幕候选 · ${pending.length}　离开后清空',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final c in pending)
                  ListTile(
                    title: Text(
                      c.summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${c.source.app} · ${c.fromModel ? "模型" : "规则"}建议${switch (c.action) {
                        Suggestion.update => "更新",
                        Suggestion.remind => "提醒",
                        _ => "记录",
                      }}',
                    ),
                    onTap: () => review(c),
                    trailing: IconButton(
                      tooltip: '忽略',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => pending.remove(c)),
                    ),
                  ),
              ],
              const Divider(height: 28),
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('生活')),
                      ButtonSegment(value: true, label: Text('工作')),
                    ],
                    selected: {work},
                    onSelectionChanged: (s) => setState(() {
                      work = s.single;
                      search.clear();
                      filter = '';
                      openOnly = false;
                    }),
                  ),
                  OutlinedButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => WorkReview(v),
                    ),
                    child: const Text('工作小结'),
                  ),
                ],
              ),
              if (people.isEmpty) const Text('新建人物后，可以按人整理原文、约定和变化。'),
              Wrap(
                spacing: 8,
                children: [
                  for (final person in people)
                    ChoiceChip(
                      label: Text('${person['name']} #${person['id']}'),
                      selected: person['id'] == chosen,
                      onSelected: (_) => setState(() {
                        chosen = person['id'];
                        filter = '';
                        search.clear();
                        openOnly = false;
                      }),
                    ),
                ],
              ),
              if (p != null) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    [
                      p['alias'],
                      p['relation'],
                    ].where((s) => s != '').join(' · '),
                  ),
                  subtitle: Text(p['note']),
                  trailing: Wrap(
                    children: [
                      IconButton(
                        tooltip: '编辑人物',
                        onPressed: () => person(p),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                      IconButton(
                        tooltip: '删除人物',
                        icon: const Icon(Icons.person_remove_outlined),
                        onPressed: () async {
                          final ok = await fields(
                            '删除人物及其全部原文和事件？',
                            {},
                            save: '删除',
                          );
                          if (ok != null && mounted) {
                            setState(() {
                              v.removePerson(chosen!);
                              chosen = null;
                            });
                          }
                        },
                      ),
                    ],
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(Icons.timeline),
                    label: const Text('人物脉络'),
                    onPressed: () {
                      final id = chosen!;
                      Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => PeopleTrail(v, id, work: work),
                        ),
                      );
                    },
                  ),
                ),
                TextField(
                  controller: search,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: '查找摘要或原文',
                  ),
                  onChanged: (s) => setState(() => filter = s),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilterChip(
                    label: const Text('只看未完成承诺'),
                    selected: openOnly,
                    onSelected: (on) => setState(() => openOnly = on),
                  ),
                ),
                if (rows.isEmpty) const Text('暂无匹配记录'),
                for (final e in rows)
                  ExpansionTile(
                    key: ValueKey(e['id']),
                    title: Text(e['summary']),
                    subtitle: Text(
                      '#${e['id']} · ${DateTime.fromMillisecondsSinceEpoch(e['at'])} · ${e['app']} · ${e['historical'] == 1
                          ? "已替代"
                          : e['task'] == 0
                          ? "记录"
                          : e['done'] == 1
                          ? "已完成"
                          : "待完成"}',
                    ),
                    children: [
                      if (e['replaces'] != null) Text('替代事件 #${e["replaces"]}'),
                      SelectableText(e['raw']),
                      if (e['owner'] == 'cancelled') const Text('已取消'),
                      if (e['owner'] == 'other') const Text('等待对方'),
                      if (e['due'] != null)
                        Text(
                          '约定 ${DateTime.fromMillisecondsSinceEpoch(e["due"])}',
                        ),
                      if (e['historical'] == 0)
                        TextButton(
                          onPressed: () async {
                            await reviewAction(
                              context,
                              v,
                              e,
                              judge,
                              model: false,
                            );
                            if (mounted) setState(() {});
                          },
                          child: const Text('更正承诺'),
                        ),
                      TextButton(
                        onPressed: () =>
                            setState(() => v.setWork(e['id'], !work)),
                        child: Text(work ? '移到生活' : '移到工作'),
                      ),
                      Wrap(
                        children: [
                          if (e['task'] == 1 &&
                              e['done'] == 0 &&
                              e['historical'] == 0)
                            TextButton(
                              onPressed: () =>
                                  setState(() => v.finish(e['id'])),
                              child: const Text('标记完成'),
                            ),
                          TextButton(
                            onPressed: () async {
                              final ok = await fields(
                                '删除这条原文和摘要？',
                                {},
                                save: '删除',
                              );
                              if (ok != null && mounted) {
                                setState(() => v.forget(e['id']));
                              }
                            },
                            child: const Text('删除原文'),
                          ),
                        ],
                      ),
                    ],
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
