import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/drama.dart';
import '../models/media_source.dart';

/// 详情页缓存：目录/简介/封面。第二次打开直接出内容，再后台刷新。
class DetailCache {
  static String _safe(String s) => s.replaceAll(RegExp(r'[^\w\-]'), '_');

  static String _hash(String s) {
    var h = 0x811c9dc5;
    for (final c in s.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    return h.toRadixString(16).padLeft(8, '0');
  }

  static Future<File> _file(String sourceId, String pageUrl) async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/detail/${_safe(sourceId)}');
    if (!await dir.exists()) await dir.create(recursive: true);
    return File('${dir.path}/${_hash(pageUrl)}.json');
  }

  static Future<DramaDetail?> read(MediaSource source, String pageUrl) async {
    try {
      final f = await _file(source.id, pageUrl);
      if (!await f.exists()) return null;
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      final eps = (j['episodes'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Episode(name: '${e['n'] ?? ''}', url: '${e['u'] ?? ''}'))
          .where((e) => e.url.isNotEmpty)
          .toList();
      if (eps.isEmpty) return null;
      return DramaDetail(
        title: j['title'] as String? ?? source.name,
        pageUrl: j['pageUrl'] as String? ?? pageUrl,
        source: source,
        cover: j['cover'] as String?,
        desc: j['desc'] as String?,
        episodes: eps,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> write(DramaDetail d) async {
    try {
      final f = await _file(d.source.id, d.pageUrl);
      await f.writeAsString(
        jsonEncode({
          'title': d.title,
          'pageUrl': d.pageUrl,
          if (d.cover != null) 'cover': d.cover,
          if (d.desc != null) 'desc': d.desc,
          'episodes': [
            for (final e in d.episodes) {'n': e.name, 'u': e.url},
          ],
        }),
      );
    } catch (_) {}
  }
}
