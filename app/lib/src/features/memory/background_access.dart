import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'follow_up.dart';
import 'project_book.dart';

enum Evidence { none, sameName, duplicate }

enum Advice { quiet, observe, review }

// Restrict the local classifier to the consented photo-import scenario.
Evidence photoEvidence(String text) {
  if (!text.contains('导入') ||
      RegExp('未导入|没有导入|导入失败|假设|如果|是否|[？?]').hasMatch(text)) {
    return Evidence.none;
  }
  if (RegExp('同一张|相同内容|同一份照片').hasMatch(text) &&
      RegExp('导入.{0,4}(两次|2次|两遍|2遍)').hasMatch(text) &&
      RegExp('(仍|还|保留|出现|产生|变成).{0,5}(两份|2份|两张|2张)').hasMatch(text)) {
    return Evidence.duplicate;
  }
  if (RegExp('同名|文件名相同').hasMatch(text) && RegExp('照片|图片|文件').hasMatch(text)) {
    return Evidence.sameName;
  }
  return Evidence.none;
}

typedef Post =
    Future<Map<String, dynamic>> Function(String, Map<String, String>);

class DecisionConnection {
  DecisionConnection(this.origin);
  final Uri origin;
  Cookie? _session;
  final _client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  void close() => _client.close(force: true);

  Future<Map<String, dynamic>> post(
    String path,
    Map<String, String> fields,
  ) async {
    final req = await _client.postUrl(origin.resolve(path));
    req.followRedirects = false;
    req.headers.contentType = ContentType.json;
    if (_session != null) req.cookies.add(_session!);
    req.write(jsonEncode(fields));
    final response = await req.close();
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode != 200) throw const HttpException('请求失败');
    if (path == '/api/login') {
      _session = response.cookies
          .where((c) => c.name == 'tt_session')
          .firstOrNull;
      if (_session == null) throw const FormatException('登录未成功');
    }
    final value = jsonDecode(body);
    if (value is! Map<String, dynamic>) throw const FormatException('无效的服务响应');
    return value;
  }
}

final backgroundProvider = Provider<BackgroundAccess>((ref) {
  final access = BackgroundAccess();
  final book = ref.read(projectBookProvider);
  book.onProgress = (moment) => unawaited(access.assess(book, moment));
  access.addListener(() {
    if (access.stepId != null) return;
    for (final step in book.steps.values) {
      if (step.phase != null) step.clearEvidence();
    }
    book.save();
  });
  ref.onDispose(() {
    book.onProgress = null;
    access.dispose();
  });
  return access;
});

class BackgroundAccess extends ChangeNotifier {
  String? stepId;
  String? _grant;
  Post? _send;
  VoidCallback? _close;
  int _revision = 0;
  Timer? _expiry;

  Future<void> assess(ProjectBook book, Moment moment) async {
    final step = book.steps.values.where((s) => s.id == stepId).firstOrNull;
    if (step == null ||
        step.trigger != Trigger.photoImport ||
        !book.eligible(step, DateTime.now()) ||
        moment.excluded ||
        step.source == moment.id) {
      return;
    }
    final source = book.moments[step.source]!;
    if (moment.project != source.project ||
        moment.start.isBefore(source.end) ||
        step.evidenceId == moment.id) {
      return;
    }
    final text = moment.note;
    final signal = photoEvidence(text);
    if (signal == Evidence.none) {
      if (step.evidenceId == null) {
        step.phase = ProgressPhase.filtered;
        book.save();
      }
      return;
    }
    step.evidenceId = moment.id;
    step.phase = ProgressPhase.requested;
    book.save();
    final result = await decide(step.id, signal);
    if (stepId != step.id ||
        book.moments[moment.id]?.note != moment.note ||
        step.evidenceId != moment.id ||
        !book.eligible(step, DateTime.now()) ||
        step.trigger != Trigger.photoImport) {
      return;
    }
    step.phase = result == Advice.review && signal == Evidence.duplicate
        ? ProgressPhase.suggestion
        : result == null
        ? ProgressPhase.failed
        : result == Advice.observe
        ? ProgressPhase.observed
        : ProgressPhase.quiet;
    book.save();
  }

  Future<void> allow(String step, Post post, {VoidCallback? close}) async {
    final revision = ++_revision;
    final result = await post('/api/follow/grant', {
      'condition': 'photoImport',
    }).timeout(const Duration(seconds: 10));
    if (revision != _revision) {
      close?.call();
      return;
    }
    if (result['grant'] is! String) {
      throw const FormatException('未收到授权');
    }
    _grant = result['grant'] as String;
    stepId = step;
    _expiry = Timer(const Duration(hours: 1), revoke);
    _send = post;
    _close = close;
    notifyListeners();
  }

  Future<Advice?> decide(String step, Evidence signal) async {
    if (stepId != step || _send == null) return null;
    final revision = _revision;
    try {
      final result = await _send!('/api/follow/decide', {
        'grant': _grant!,
        'evidence': signal.name,
      }).timeout(const Duration(seconds: 8));
      if (revision != _revision || result['evidence'] != signal.name) {
        return null;
      }
      return Advice.values.where((v) => v.name == result['action']).firstOrNull;
    } on Exception {
      return null;
    }
  }

  Future<void> revoke() async {
    final send = _send, grant = _grant, close = _close;
    _revision++;
    _expiry?.cancel();
    stepId = null;
    _grant = null;
    _send = null;
    _close = null;
    notifyListeners();
    try {
      if (send != null && grant != null) {
        await send('/api/follow/revoke', {
          'grant': grant,
        }).timeout(const Duration(seconds: 6));
      }
    } on Exception {
      // The local grant is already gone. The short server lease also expires.
    } finally {
      close?.call();
    }
  }

  @override
  void dispose() {
    _revision++;
    _expiry?.cancel();
    _close?.call();
    super.dispose();
  }
}

class BackgroundSettings extends ConsumerWidget {
  const BackgroundSettings({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(backgroundProvider);
    final book = ref.watch(projectBookProvider);
    return ListenableBuilder(
      listenable: access,
      builder: (context, _) => ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('后台增强 · 单独授权'),
        subtitle: Text(
          access.stepId == null ? '已关闭。单次 AI 总结不会开启此功能。' : '仅本次运行，限一条照片去重跟进。',
        ),
        trailing: TextButton(
          onPressed: access.stepId != null
              ? access.revoke
              : () => showDialog<void>(
                  context: context,
                  builder: (_) => _Consent(book, access),
                ),
          child: Text(access.stepId == null ? '查看范围' : '撤销'),
        ),
      ),
    );
  }
}

class _Consent extends StatefulWidget {
  const _Consent(this.book, this.access);
  final ProjectBook book;
  final BackgroundAccess access;
  @override
  State<_Consent> createState() => _ConsentState();
}

class _ConsentState extends State<_Consent> {
  String address = '', account = '', secret = '';
  FollowUp? step;
  bool pending = false;
  String? error;
  Future<void> _connect() async {
    final origin = Uri.tryParse(address);
    if (origin == null ||
        origin.scheme != 'https' ||
        origin.host.isEmpty ||
        origin.userInfo.isNotEmpty) {
      setState(() => error = '请填写你信任的 HTTPS 服务地址');
      return;
    }
    setState(() => pending = true);
    final connection = DecisionConnection(origin);
    try {
      await connection
          .post('/api/login', {'email': account, 'password': secret})
          .timeout(const Duration(seconds: 10));
      if (!mounted ||
          !widget.book.eligible(step!, DateTime.now()) ||
          step!.trigger != Trigger.photoImport) {
        throw const FormatException('跟进已失效');
      }
      await widget.access.allow(
        step!.id,
        connection.post,
        close: connection.close,
      );
      if (mounted) Navigator.pop(context);
    } on Exception {
      connection.close();
      if (mounted) {
        setState(() {
          pending = false;
          error = '授权失败，仍可使用本地跟进。';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final candidates = widget.book.steps.values.where(
      (s) =>
          s.trigger == Trigger.photoImport &&
          widget.book.eligible(s, DateTime.now()),
    );
    return PopScope(
      canPop: !pending,
      child: AlertDialog(
        title: const Text('授权一个跟进事项'),
        content: SizedBox(
          width: 450,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('仅用本机新增备注判断照片导入进展。登录信息只交给你指定的服务。本次运行有效，最长一小时。'),
                const Text(
                  '授权时发送 condition = photoImport。命中时只发送随机授权编号 grant 和 evidence（sameName 同名或 duplicate 已确认重复）。不发送备注、项目名、窗口标题和日记。撤销仅提交授权编号。',
                ),
                if (candidates.isEmpty) const Text('请先在项目记录中确认照片去重跟进。'),
                for (final s in candidates)
                  ListTile(
                    title: Text(s.action),
                    subtitle: Text(widget.book.moments[s.source]!.project),
                    selected: s == step,
                    trailing: s == step ? const Icon(Icons.check) : null,
                    onTap: pending ? null : () => setState(() => step = s),
                  ),
                TextField(
                  enabled: !pending,
                  decoration: const InputDecoration(labelText: '可信服务地址（HTTPS）'),
                  onChanged: (v) => address = v.trim(),
                ),
                TextField(
                  enabled: !pending,
                  decoration: const InputDecoration(labelText: '服务账户邮箱'),
                  onChanged: (v) => account = v.trim(),
                ),
                TextField(
                  enabled: !pending,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: '登录密码，仅本次使用'),
                  onChanged: (v) => secret = v,
                ),
                if (error != null) Text(error!),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: pending ? null : () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: pending || step == null ? null : _connect,
            child: Text(pending ? '正在授权…' : '登录并开启'),
          ),
        ],
      ),
    );
  }
}
