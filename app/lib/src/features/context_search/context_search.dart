import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import '../memory/project_book.dart';

class RecallScope {
  String project = '', period = '';
  String resolve(ProjectBook book, String input, {bool remember = false}) {
    final names =
        book.visible
            .map((m) => m.project)
            .where((p) => p.isNotEmpty)
            .toSet()
            .toList()
          ..sort((a, b) => b.length.compareTo(a.length));
    final name = names
        .where((p) => input.toLowerCase().contains(p.toLowerCase()))
        .firstOrNull;
    final when = RegExp('上周|本周|这周|今天|昨天|最近').firstMatch(input)?.group(0);
    final use = name ?? (names.contains(project) ? project : '');
    final time = when ?? (name == null || name == project ? period : '');
    if (remember) {
      project = use;
      period = time;
    }
    return '${when == null ? time : ""}${name == null ? use : ""}$input';
  }
}

String normalizeConcepts(String value) => value
    .toLowerCase()
    .replaceAll(RegExp('拍板|定下|敲定|定了'), '决定')
    .replaceAll(RegExp('相片|图片'), '照片')
    .replaceAll(RegExp('移除|清除'), '删除')
    .replaceAll(RegExp('备份|留存'), '保存')
    .replaceAll(RegExp('接着做|待处理'), '下一步')
    .replaceAll('那为什么', '为什么');

Future<List<int>> rankLocal(List<String> input, {int port = 11434}) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 3)
    ..findProxy = (_) => 'DIRECT';
  try {
    final req = await client.postUrl(
      Uri.parse('http://127.0.0.1:$port/api/embed'),
    );
    req.followRedirects = false;
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode({'model': 'bge-m3', 'input': input}));
    final res = await req.close().timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) throw const HttpException('unavailable');
    final data = jsonDecode(
      await res
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 15)),
    );
    if (data is! Map || data['embeddings'] is! List) {
      throw const FormatException();
    }
    final vectors = data['embeddings'] as List;
    if (vectors.length != input.length ||
        vectors.any(
          (v) =>
              v is! List ||
              v.isEmpty ||
              v.any((x) => x is! num) ||
              v.length != vectors.first.length,
        )) {
      throw const FormatException();
    }
    final scores = <int, double>{};
    for (var i = 1; i < vectors.length; i++) {
      double dot = 0, x = 0, y = 0;
      for (var j = 0; j < vectors.first.length; j++) {
        final a = (vectors.first[j] as num).toDouble(),
            b = (vectors[i][j] as num).toDouble();
        dot += a * b;
        x += a * a;
        y += b * b;
      }
      final score = dot / sqrt(x * y);
      if (score >= 0.5) scores[i - 1] = score;
    }
    return scores.keys.toList()
      ..sort((a, b) => scores[b]!.compareTo(scores[a]!));
  } finally {
    client.close(force: true);
  }
}

Future<List<int>?> previewSearch(
  BuildContext context,
  List<String> input,
) async {
  final allowed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('交给本机 Ollama 进行语义检索？'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Text(
            '请先核对本机 bge-m3 服务。以下是问题及最近的候选原文，最多 40 条。\n\n${input.join("\n\n")}',
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('本机检索'),
        ),
      ],
    ),
  );
  if (allowed != true) return null;
  return rankLocal(input);
}
