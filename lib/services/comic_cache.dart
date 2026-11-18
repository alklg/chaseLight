import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/drama.dart';

/// 漫画章节的图片地址缓存。只存 URL 列表（一话几 KB），图片本身交给
/// CachedNetworkImage 的系统缓存，避免一话几十张图把磁盘撑爆。
///
/// 目录结构沿用 NovelCache：`<doc>/comic/<源id>/<书的哈希>/<话序号>.json`
class ComicCache {
  static Future<Directory> _dir(String sourceId, String bookUrl) async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory(
      '${base.path}/comic/${_safe(sourceId)}/${_hash(bookUrl)}',
    );
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static String _safe(String s) => s.replaceAll(RegExp(r'[^\w\-]'), '_');

  /// FNV-1a，和 NovelCache 一致：同一本书的 URL 永远落到同一个目录
  static String _hash(String s) {
    var h = 0x811c9dc5;
    for (final c in s.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    return h.toRadixString(16).padLeft(8, '0');
  }

  static Future<File> _file(String sourceId, String bookUrl, int index) async {
    final dir = await _dir(sourceId, bookUrl);
    return File('${dir.path}/$index.json');
  }

  static Future<ComicGallery?> read(
    String sourceId,
    String bookUrl,
    int index,
  ) async {
    try {
      final file = await _file(sourceId, bookUrl, index);
      if (!await file.exists()) return null;
      final map = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final images = (map['images'] as List).cast<String>();
      if (images.isEmpty) return null;
      return ComicGallery(
        title: map['title'] as String? ?? '',
        url: map['url'] as String? ?? '',
        images: images,
        nextUrl: map['nextUrl'] as String?,
        prevUrl: map['prevUrl'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> write(
    String sourceId,
    String bookUrl,
    int index,
    ComicGallery gallery,
  ) async {
    try {
      final file = await _file(sourceId, bookUrl, index);
      await file.writeAsString(
        jsonEncode({
          'title': gallery.title,
          'url': gallery.url,
          'images': gallery.images,
          'nextUrl': gallery.nextUrl,
          'prevUrl': gallery.prevUrl,
          'savedAt': DateTime.now().toIso8601String(),
        }),
      );
    } catch (_) {
      // 缓存失败不该影响看图
    }
  }

  static Future<Set<int>> cachedIndexes(String sourceId, String bookUrl) async {
    try {
      final dir = await _dir(sourceId, bookUrl);
      final out = <int>{};
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        final idx = int.tryParse(name.replaceAll('.json', ''));
        if (idx != null) out.add(idx);
      }
      return out;
    } catch (_) {
      return {};
    }
  }
}
