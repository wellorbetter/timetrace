import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'follow_up.dart';
import '../shared_actions/shared_actions.dart';
import 'project_book.dart';

final sharingProvider = Provider<LocalShare>((ref) {
  final book = ref.watch(projectBookProvider);
  final service = LocalShare(book);
  if (book.steps.values.any((step) => step.pairing != null)) {
    unawaited(service.start());
  }
  ref.onDispose(service.close);
  return service;
});

class LocalShare {
  LocalShare(this.book, {this.port = 47882});
  final ProjectBook book;
  final int port;
  HttpServer? _server;
  bool _disposed = false;
  Future<int?> start() async {
    if (_server != null) return _server!.port;
    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
      if (_disposed) {
        await server.close();
        return null;
      }
      _server = server;
      server.listen(_respond);
      return server.port;
    } on SocketException {
      return null;
    }
  }

  void close() {
    _disposed = true;
    _server?.close(force: true);
  }

  Future<void> _respond(HttpRequest request) async {
    final response = request.response;
    response.headers.contentType = ContentType.json;
    response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
    final path = request.uri.pathSegments;
    final step = path.length == 2 && path.first == 'follow'
        ? book.steps.values.where((s) => s.id == path.last).firstOrNull
        : null;
    final now = DateTime.now();
    if (step == null ||
        request.headers['origin'] != null ||
        step.pairing == null ||
        request.headers['x-follow-key']?.join(',') != step.pairing ||
        book.moments[step.source]?.excluded != false ||
        step.status == FollowStatus.cancelled ||
        !step.until.isAfter(now)) {
      response.statusCode = 403;
    } else if (!book.mayPrompt(step)) {
      // A 403 disconnects the paired client. Pausing must keep the lease.
      if (request.method == 'GET') {
        response.write(jsonEncode({'id': step.id, 'status': 'waiting'}));
      } else {
        response.statusCode = HttpStatus.conflict;
      }
    } else if (request.method == 'POST' &&
        !applyConfirmedAction(step, request.headers['x-confirm']?.join(','), now)) {
      response.statusCode = 403;
    } else if (request.method != 'GET' && request.method != 'POST') {
      response.statusCode = 405;
    } else {
      if (request.method == 'POST') book.save();
      response.write(
        jsonEncode({
          'id': step.id,
          'status': step.status == FollowStatus.done
              ? 'done'
              : step.due(now)
              ? 'open'
              : 'waiting',
          if (step.due(now)) 'summary': step.sharedSummary,
          'canFinish': step.canFinish,
          if (step.canSnooze) 'canSnooze': true,
        }),
      );
    }
    await response.close();
  }
}

class ShareAction extends ConsumerWidget {
  const ShareAction(this.book, this.step, {super.key});
  final ProjectBook book;
  final FollowUp step;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      icon: const Icon(Icons.link, size: 18),
      label: Text(step.pairing == null ? '共享给本机助手' : '查看配对码或撤销'),
      onPressed: () async {
        final port = await ref.read(sharingProvider).start();
        if (!context.mounted) return;
        var summary = step.sharedSummary ?? step.action;
        var writable = step.canFinish;
        var snooze = step.canSnooze;
        await showDialog<void>(
          context: context,
          builder: (context) => StatefulBuilder(
            builder: (context, update) => AlertDialog(
              title: const Text('仅共享这条跟进'),
              content: SizedBox(
                width: 420,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '配对码等同访问权限，只交给信任的本机助手。仅提供下方摘要和事项状态。修改跟进条件后需要重新配对。',
                      ),
                      if (port == null) const Text('本机连接暂不可用，可以继续独立使用。'),
                      if (step.pairing == null) ...[
                        TextFormField(
                          initialValue: summary,
                          maxLength: 240,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: '允许查看的摘要',
                          ),
                          onChanged: (v) => update(() => summary = v.trim()),
                        ),
                        CheckboxListTile(
                          value: writable,
                          title: const Text('允许在助手中确认完成'),
                          onChanged: (v) => update(() => writable = v!),
                        ),
                        CheckboxListTile(
                          value: snooze,
                          title: const Text('允许在助手中延后一小时'),
                          onChanged: (v) => update(() => snooze = v!),
                        ),
                      ] else ...[
                        Text('${step.sharedRights} · $summary'),
                        const Divider(),
                        SelectableText('${step.id}.${step.pairing}'),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('关闭'),
                ),
                if (step.pairing == null)
                  FilledButton(
                    onPressed:
                        port == null || summary.isEmpty || summary.length > 240
                        ? null
                        : () {
                            step.share(summary, writable: writable, snooze: snooze);
                            book.save();
                            update(() {});
                          },
                    child: const Text('生成配对码'),
                  )
                else
                  TextButton(
                    onPressed: () {
                      step.unlink();
                      book.save();
                      Navigator.pop(context);
                    },
                    child: const Text('撤销授权'),
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
