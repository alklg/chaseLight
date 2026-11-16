import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/drama.dart';
import '../models/media_source.dart';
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
    // 冷启动网络还没就绪，等一下再跑，避免一上来全失败
    Future<void>.delayed(const Duration(seconds: 3), () => _pump());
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
    _patch(key, total: detail.episodes.length);

    final dir = await getApplicationDocumentsDirectory();
    final outDir = Directory('${dir.path}/downloads');
    if (!await outDir.exists()) await outDir.create(recursive: true);
    final file = File('${outDir.path}/${_safe(task.title)}.txt');

    // 断点续写：上次已经下到 done 章，就直接从 done 往后追加
    final alreadyDone = task.done.clamp(0, detail.episodes.length);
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

    for (var i = done; i < detail.episodes.length; i++) {
      final ep = detail.episodes[i];
      try {
        final c = await engine.chapter(source, ep.url, fallbackTitle: ep.name);
        sink
          ..writeln(ep.name)
          ..writeln()
          ..writeln(c.paragraphs.join('\n\n'))
          ..writeln();
      } catch (_) {
        sink
          ..writeln(ep.name)
          ..writeln()
          ..writeln('[本章抓取失败]')
          ..writeln();
      }
      await sink.flush();
      done = i + 1;
      _patch(key, done: done, path: file.path);
      // 每章都落盘：进程被杀后重启能接着下，而不是从头来
      await _save();
    }

    await sink.flush();
    await sink.close();
    _patch(key, status: DlStatus.done, done: done, path: file.path);
    await _save();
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
