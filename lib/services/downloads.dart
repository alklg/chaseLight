import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/drama.dart';
import '../models/media_source.dart';
import 'detail_cache.dart';
import 'novel_cache.dart';
import 'rule_engine.dart';
import 'store.dart';

enum DlStatus { queued, running, done, failed }

/// 一本书的离线下载任务。
class DownloadTask {
  const DownloadTask({
    required this.key,
    required this.sourceId,
    required this.title,
    required this.pageUrl,
    this.cover,
    this.total = 0,
    this.done = 0,
    this.status = DlStatus.queued,
    this.error,
    this.path,
    this.attempts = 0,
    this.mediaUrl,
    this.episode,
  });

  final String key;
  final String sourceId;
  final String title;
  final String pageUrl;
  final String? cover;
  final int total;
  final int done;
  final DlStatus status;
  final String? error;
  final String? path;
  final int attempts;

  /// 视频任务：直链（mp4）或 m3u8 地址
  final String? mediaUrl;
  final String? episode;

  double get progress => total <= 0 ? 0 : (done / total).clamp(0, 1);

  DownloadTask copyWith({
    int? total,
    int? done,
    DlStatus? status,
    String? error,
    String? path,
    int? attempts,
    String? mediaUrl,
    String? episode,
  }) => DownloadTask(
    key: key,
    sourceId: sourceId,
    title: title,
    pageUrl: pageUrl,
    cover: cover,
    total: total ?? this.total,
    done: done ?? this.done,
    status: status ?? this.status,
    error: error ?? this.error,
    path: path ?? this.path,
    attempts: attempts ?? this.attempts,
    mediaUrl: mediaUrl ?? this.mediaUrl,
    episode: episode ?? this.episode,
  );

  Map<String, dynamic> toJson() => {
    'key': key,
    'sourceId': sourceId,
    'title': title,
    'pageUrl': pageUrl,
    if (cover != null) 'cover': cover,
    'total': total,
    'done': done,
    'status': status.name,
    if (error != null) 'error': error,
    if (path != null) 'path': path,
    'attempts': attempts,
    if (mediaUrl != null) 'mediaUrl': mediaUrl,
    if (episode != null) 'episode': episode,
  };

  factory DownloadTask.fromJson(Map<String, dynamic> j) => DownloadTask(
    key: j['key'] as String? ?? '',
    sourceId: j['sourceId'] as String? ?? '',
    title: j['title'] as String? ?? '',
    pageUrl: j['pageUrl'] as String? ?? '',
    cover: j['cover'] as String?,
    total: (j['total'] as num?)?.toInt() ?? 0,
    done: (j['done'] as num?)?.toInt() ?? 0,
    status: DlStatus.values.firstWhere(
      (s) => s.name == j['status'],
      orElse: () => DlStatus.queued,
    ),
    error: j['error'] as String?,
    path: j['path'] as String?,
    attempts: (j['attempts'] as num?)?.toInt() ?? 0,
    mediaUrl: j['mediaUrl'] as String?,
    episode: j['episode'] as String?,
  );
}

/// 下载队列：常驻内存、单线程顺序跑，任务落盘，重启后继续排队。
class DownloadManager extends ChangeNotifier {
  DownloadManager._();

  static final DownloadManager instance = DownloadManager._();

  static const _kBg = 'downloads.v1';

  AppStore? _store;
  final List<DownloadTask> _tasks = [];
  bool _working = false;
  SourceRuleEngine? _engine;

  /// 这次启动已经尝试回填过的书，失败的不反复读大文件
  final Set<String> _backfillTried = {};

  List<DownloadTask> get tasks => List.unmodifiable(_tasks);

  int get activeCount => _tasks.where((t) => t.status != DlStatus.done).length;

  DownloadTask? byKey(String key) {
    for (final t in _tasks) {
      if (t.key == key) return t;
    }
    return null;
  }

  Future<void> init(AppStore store) async {
    _store = store;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kBg);
      if (raw != null && raw.isNotEmpty) {
        for (final e in jsonDecode(raw) as List) {
          if (e is Map) {
            _tasks.add(DownloadTask.fromJson(Map<String, dynamic>.from(e)));
          }
        }
      }
    } catch (_) {}
    // 上次没跑完的（退出时还在 running），重新排队
    for (var i = 0; i < _tasks.length; i++) {
      if (_tasks[i].status == DlStatus.running) {
        _tasks[i] = _tasks[i].copyWith(status: DlStatus.queued);
      }
    }
    notifyListeners();
    // 老版本下载只写了整本 txt，阅读器读不到，启动时补一次分章缓存
    unawaited(_backfillFromTxt());
    // 冷启动网络还没就绪，等一下再跑，避免一上来全失败
    Future<void>.delayed(const Duration(seconds: 3), () => _pump());
  }

  /// 把「只有 txt、没有分章缓存」的旧下载补成阅读器能读的 NovelCache。
  ///
  /// 按章节名在 txt 里顺序定位切段：章节名由下载时原样写入，顺序可靠；
  /// 对不上的（缺太多章节名）整本跳过——宁可不缓存，也不给错位正文。
  Future<void> _backfillFromTxt() async {
    final store = _store;
    if (store == null) return;
    for (final task in _tasks) {
      // 下载中/排队中的等下完再说；视频没有章节结构，跳过
      if (task.mediaUrl != null) continue;
      if (task.status == DlStatus.queued || task.status == DlStatus.running) {
        continue;
      }
      if (!_backfillTried.add(task.key)) continue;
      final path = task.path;
      if (path == null) continue;
      final cached = await NovelCache.cachedIndexes(
        task.sourceId,
        task.pageUrl,
      );
      MediaSource? found;
      for (final s in store.sources) {
        if (s.id == task.sourceId) {
          found = s;
          break;
        }
      }
      if (found == null) continue;
      final detail = await DetailCache.read(found, task.pageUrl);
      if (detail == null || detail.episodes.isEmpty) continue;
      // 已经缓存齐了就不必再读那个几 MB 的 txt
      if (cached.length >= detail.episodes.length) continue;
      final file = File(path);
      if (!await file.exists()) continue;

      late final List<String> lines;
      try {
        lines = (await file.readAsString()).split('\n');
      } catch (_) {
        continue;
      }

      // 每章标题所在行；找不到记 -1
      final starts = <int>[];
      var cursor = 0;
      for (final ep in detail.episodes) {
        final name = ep.name.trim();
        var hit = -1;
        if (name.isEmpty) {
          // 空标题会匹配到任意空行，直接当没找到
          starts.add(hit);
          continue;
        }
        for (var i = cursor; i < lines.length; i++) {
          if (lines[i].trim() == name) {
            hit = i;
            cursor = i + 1;
            break;
          }
        }
        starts.add(hit);
      }
      final hits = starts.where((i) => i >= 0).length;
      // 命中不到八成，说明这份 txt 和当前目录对不上，别硬切
      if (hits * 10 < detail.episodes.length * 8) continue;

      for (var i = 0; i < starts.length; i++) {
        final begin = starts[i];
        if (begin < 0) continue;
        // 已经联网读到过的章节不覆盖
        if (cached.contains(i)) continue;
        var end = lines.length;
        for (var j = i + 1; j < starts.length; j++) {
          if (starts[j] > begin) {
            end = starts[j];
            break;
          }
        }
        final paragraphs = <String>[];
        for (var k = begin + 1; k < end; k++) {
          final line = lines[k].trim();
          if (line.isEmpty) continue;
          if (line == '[本章抓取失败]') break;
          paragraphs.add(line);
        }
        if (paragraphs.isEmpty) continue;
        final ep = detail.episodes[i];
        await NovelCache.write(
          task.sourceId,
          task.pageUrl,
          i,
          ChapterContent(
            title: ep.name,
            url: ep.url,
            paragraphs: paragraphs,
            charCount: paragraphs.fold<int>(0, (n, p) => n + p.length),
          ),
        );
      }
    }
  }

  Future<DownloadTask> enqueue({
    required MediaSource source,
    required String title,
    required String pageUrl,
    String? cover,
  }) async {
    final key = '${source.id}|$pageUrl';
    final exist = byKey(key);
    if (exist != null) return exist;

    final task = DownloadTask(
      key: key,
      sourceId: source.id,
      title: title,
      pageUrl: pageUrl,
      cover: cover,
    );
    _tasks.insert(0, task);
    await _save();
    notifyListeners();

    // 下载的自动收藏
    final store = _store;
    if (store != null && !store.isFavorite(source.id, pageUrl)) {
      unawaited(
        store.toggleFavorite(
          FavoriteItem(
            sourceId: source.id,
            sourceName: source.name,
            title: title,
            detailUrl: pageUrl,
            cover: cover,
            kind: source.kind,
            addedAt: DateTime.now(),
          ),
        ),
      );
    }

    unawaited(_pump());
    return task;
  }

  Future<DownloadTask> enqueueVideo({
    required MediaSource source,
    required String title,
    required String episode,
    required String mediaUrl,
    required String pageUrl,
    String? cover,
  }) async {
    final key = '${source.id}|$pageUrl|$episode';
    final exist = byKey(key);
    if (exist != null) return exist;
    final task = DownloadTask(
      key: key,
      sourceId: source.id,
      title: title,
      pageUrl: pageUrl,
      cover: cover,
      mediaUrl: mediaUrl,
      episode: episode,
    );
    _tasks.insert(0, task);
    await _save();
    notifyListeners();
    unawaited(_pump());
    return task;
  }

  Future<void> retry(String key) async {
    final i = _tasks.indexWhere((t) => t.key == key);
    if (i < 0) return;
    _tasks[i] = _tasks[i].copyWith(
      status: DlStatus.queued,
      error: null,
      done: 0,
      total: 0,
    );
    await _save();
    notifyListeners();
    unawaited(_pump());
  }

  Future<void> remove(String key) async {
    final i = _tasks.indexWhere((t) => t.key == key);
    if (i < 0) return;
    final t = _tasks.removeAt(i);
    await _save();
    notifyListeners();
    final p = t.path;
    if (p != null) {
      try {
        final f = File(p);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
  }

  Future<void> _pump() async {
    if (_working) return;
    _working = true;
    try {
      while (true) {
        final i = _tasks.indexWhere((t) => t.status == DlStatus.queued);
        if (i < 0) break;
        final key = _tasks[i].key;
        _patch(key, status: DlStatus.running);
        try {
          await _run(key);
        } catch (e) {
          final cur = byKey(key);
          final attempts = (cur?.attempts ?? 0) + 1;
          final missingSource = '$e'.contains('源已删除');
          if (!missingSource && attempts < 3) {
            // 网络抖动先自己退避重排，不要立刻变成失败
            _patch(
              key,
              status: DlStatus.queued,
              error: '$e',
              attempts: attempts,
            );
            await _save();
            await Future.delayed(Duration(seconds: 4 * attempts));
            continue;
          }
          _patch(key, status: DlStatus.failed, error: '$e', attempts: attempts);
        }
        await _save();
      }
    } finally {
      _working = false;
    }
  }

  Future<void> _run(String key) async {
    final store = _store;
    if (store == null) throw StateError('store not ready');
    final task = byKey(key);
    if (task == null) return;

    MediaSource? source;
    for (final s in store.sources) {
      if (s.id == task.sourceId) source = s;
    }
    if (source == null) throw StateError('源已删除');

    if (task.mediaUrl != null) {
      await _runVideo(key, source, task);
      return;
    }

    final engine = _engine ??= SourceRuleEngine();
    final detail = await engine.detail(
      source,
      task.pageUrl,
      fallbackTitle: task.title,
      fallbackCover: task.cover,
    );
    // 目录一起落盘：没网时从下载页/收藏点进来，章节列表还能出得来
    unawaited(DetailCache.write(detail));
    _patch(key, total: detail.episodes.length);

    final dir = await getApplicationDocumentsDirectory();
    final outDir = Directory('${dir.path}/downloads');
    if (!await outDir.exists()) await outDir.create(recursive: true);
    final file = File('${outDir.path}/${_safe(task.title)}.txt');

    // 断点续写：上次已经下到 done 章，就直接从 done 往后追加
    final total = detail.episodes.length;
    final alreadyDone = task.done.clamp(0, total);
    final canResume = alreadyDone > 0 && await file.exists();
    final sink = canResume
        ? file.openWrite(mode: FileMode.append)
        : file.openWrite();
    if (!canResume) {
      sink.writeln(detail.title);
      sink.writeln();
    }

    var done = canResume ? alreadyDone : 0;
    _patch(key, done: done, path: file.path);
    await _save();

    // 每批并发抓 4 章。原来一章一章排队，500 章的书要十几分钟；
    // 再高容易被源站限流，4 是速度和不被封之间的折中。
    const parallel = 4;
    for (var start = done; start < total; start += parallel) {
      final end = start + parallel < total ? start + parallel : total;
      final batch = await Future.wait([
        for (var i = start; i < end; i++)
          _fetchChapter(engine, source, task, detail.episodes[i], i),
      ]);
      for (var i = start; i < end; i++) {
        final ep = detail.episodes[i];
        final c = batch[i - start];
        sink
          ..writeln(ep.name)
          ..writeln();
        sink.writeln(c == null ? '[本章抓取失败]' : c.paragraphs.join('\n\n'));
        sink.writeln();
      }
      await sink.flush();
      done = end;
      _patch(key, done: done, path: file.path);
      // 每批落盘：进程被杀后重启从这批接着下，不用从头来
      await _save();
    }

    await sink.flush();
    await sink.close();
    _patch(key, status: DlStatus.done, done: done, path: file.path);
    await _save();
  }

  /// 抓一章正文，同时写进阅读器认的离线缓存。
  ///
  /// 下载和阅读原来是两套存储：下载只写整本 txt（只给导出用），
  /// 阅读器只读 NovelCache 的分章 json，于是「下完没网看不了」。
  /// 现在下到哪章就缓到哪章——下载还没跑完，已经能离线读前面的章节。
  Future<ChapterContent?> _fetchChapter(
    SourceRuleEngine engine,
    MediaSource source,
    DownloadTask task,
    Episode episode,
    int index,
  ) async {
    try {
      final c = await engine.chapter(
        source,
        episode.url,
        fallbackTitle: episode.name,
      );
      await NovelCache.write(task.sourceId, task.pageUrl, index, c);
      return c;
    } catch (_) {
      return null;
    }
  }

  /// 视频：mp4 直链直接流式落盘；m3u8 下全部分片按顺序拼成 .ts
  Future<void> _runVideo(
    String key,
    MediaSource source,
    DownloadTask task,
  ) async {
    final url = task.mediaUrl!;
    final client = http.Client();
    final headers = {
      'User-Agent': kDefaultUserAgent,
      'Referer': task.pageUrl,
      ...source.headers,
    };
    try {
      final dir = await getApplicationDocumentsDirectory();
      final outDir = Directory('${dir.path}/downloads');
      if (!await outDir.exists()) await outDir.create(recursive: true);

      // m3u8：先拿到分片列表
      String? playlist;
      if (url.toLowerCase().contains('.m3u8')) {
        final r = await client.get(Uri.parse(url), headers: headers);
        if (r.statusCode >= 400) {
          throw StateError('HTTP ${r.statusCode}');
        }
        playlist = r.body;
      }

      if (playlist != null && playlist.contains('#EXTM3U')) {
        // 主播放列表：取第一条码流
        var mediaPlaylistUrl = url;
        if (playlist!.contains('#EXT-X-STREAM-INF')) {
          final lines = playlist.split('\n');
          for (var i = 0; i < lines.length; i++) {
            if (lines[i].startsWith('#EXT-X-STREAM-INF')) {
              for (var j = i + 1; j < lines.length; j++) {
                final l = lines[j].trim();
                if (l.isEmpty || l.startsWith('#')) continue;
                mediaPlaylistUrl = Uri.parse(url).resolve(l).toString();
                break;
              }
              break;
            }
          }
          final r2 = await client.get(
            Uri.parse(mediaPlaylistUrl),
            headers: headers,
          );
          playlist = r2.body;
        }

        final base = Uri.parse(mediaPlaylistUrl);
        final segs = <String>[];
        for (final line in playlist!.split('\n')) {
          final l = line.trim();
          if (l.isEmpty || l.startsWith('#')) continue;
          segs.add(base.resolve(l).toString());
        }
        if (segs.isEmpty) throw StateError('播放列表里没有分片');

        final name = _safe('${task.title}-${task.episode ?? ''}');
        final file = File('${outDir.path}/$name.ts');
        final resume = task.done.clamp(0, segs.length);
        final canResume = resume > 0 && await file.exists();
        final sink = canResume
            ? file.openWrite(mode: FileMode.append)
            : file.openWrite();

        _patch(key, total: segs.length, done: canResume ? resume : 0);
        await _save();

        for (var i = canResume ? resume : 0; i < segs.length; i++) {
          final r = await client.get(Uri.parse(segs[i]), headers: headers);
          if (r.statusCode >= 400) {
            throw StateError('分片 ${i + 1} HTTP ${r.statusCode}');
          }
          sink.add(r.bodyBytes);
          await sink.flush();
          _patch(key, done: i + 1, path: file.path);
          await _save();
        }
        await sink.flush();
        await sink.close();
        _patch(key, status: DlStatus.done, path: file.path);
        await _save();
        return;
      }

      // 直链（mp4/flv）：流式写入，按字节进度
      final name = _safe('${task.title}-${task.episode ?? ''}');
      final ext = url.toLowerCase().contains('.mp4') ? 'mp4' : 'bin';
      final file = File('${outDir.path}/$name.$ext');
      final req = http.Request('GET', Uri.parse(url))..headers.addAll(headers);
      final resp = await client.send(req);
      if (resp.statusCode >= 400) throw StateError('HTTP ${resp.statusCode}');
      final totalBytes = resp.contentLength ?? 0;
      var received = 0;
      final sink = file.openWrite();
      _patch(key, total: totalBytes, done: 0, path: file.path);
      await for (final chunk in resp.stream) {
        sink.add(chunk);
        received += chunk.length;
        _patch(key, done: received, path: file.path);
        await _save();
      }
      await sink.flush();
      await sink.close();
      _patch(key, status: DlStatus.done, done: received, path: file.path);
      await _save();
    } finally {
      client.close();
    }
  }

  void _patch(
    String key, {
    int? total,
    int? done,
    DlStatus? status,
    String? error,
    String? path,
    int? attempts,
  }) {
    final i = _tasks.indexWhere((t) => t.key == key);
    if (i < 0) return;
    _tasks[i] = _tasks[i].copyWith(
      total: total,
      done: done,
      status: status,
      error: error,
      path: path,
      attempts: attempts,
    );
    notifyListeners();
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _kBg,
        jsonEncode(_tasks.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  String _safe(String s) => s.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
}
