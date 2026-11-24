import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../models/drama.dart';
import '../models/media_source.dart';
import '../services/downloads.dart';
import '../services/rule_engine.dart';
import '../services/store.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../widgets/glass.dart';
import 'downloads_page.dart';

/// 注入到网页里的嗅探脚本：挂钩 fetch / XHR / media.src，抓到 m3u8、mp4 就回传。
const kSniffScript = r'''
(function () {
  if (window.__zgSniff) return;
  window.__zgSniff = 1;
  function send(u) {
    try {
      if (!u || typeof u !== 'string') return;
      if (u.indexOf('blob:') === 0) return;
      if (!/\.(m3u8|mp4|flv|mpd)(\?|#|$)/i.test(u)) return;
      window.ZgSnoop.postMessage(u);
    } catch (e) {}
  }
  var of = window.fetch;
  if (of) {
    window.fetch = function (input) {
      try { send(typeof input === 'string' ? input : (input && input.url)); } catch (e) {}
      return of.apply(this, arguments);
    };
  }
  var xo = XMLHttpRequest.prototype.open;
  XMLHttpRequest.prototype.open = function (method, url) {
    try { send(url && url.toString()); } catch (e) {}
    return xo.apply(this, arguments);
  };
  try {
    var desc = Object.getOwnPropertyDescriptor(HTMLMediaElement.prototype, 'src');
    if (desc && desc.set) {
      Object.defineProperty(HTMLMediaElement.prototype, 'src', {
        configurable: true,
        get: desc.get,
        set: function (v) { try { send(v && v.toString()); } catch (e) {} return desc.set.call(this, v); }
      });
    }
  } catch (e) {}
  var setAttr = Element.prototype.setAttribute;
  Element.prototype.setAttribute = function (k, v) {
    try { if (k === 'src') send(v && v.toString()); } catch (e) {}
    return setAttr.apply(this, arguments);
  };
  document.addEventListener('DOMContentLoaded', function () {
    try {
      document.querySelectorAll('video, source').forEach(function (el) {
        send(el.src || el.getAttribute('src'));
      });
    } catch (e) {}
  });
})();
''';

enum _Phase { sniffing, starting, playing, failed }

class PlayerPage extends StatefulWidget {
  const PlayerPage({
    super.key,
    required this.source,
    required this.detail,
    required this.episode,
    this.webOnly = false,
  });

  final MediaSource source;
  final DramaDetail detail;
  final Episode episode;

  /// 强制走网页模式（详情页抓取失败时的兜底入口）
  final bool webOnly;

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> with WidgetsBindingObserver {
  final _engine = SourceRuleEngine();
  final _sniffed = <String>{};
  late final AppStore _store;

  /// 换源会替换这三个，所以不能直接用 widget 上的不可变字段
  late MediaSource _source = widget.source;
  late DramaDetail _detail = widget.detail;
  late Episode _episode = widget.episode;

  WebViewController? _web;
  VideoPlayerController? _video;
  _Phase _phase = _Phase.sniffing;
  String _currentUrl = '';
  String? _error;
  bool _injected = false;
  bool _starting = false;
  bool _recordRestored = false;
  bool _landscape = false;
  DateTime _lastSaved = DateTime.fromMillisecondsSinceEpoch(0);

  // 全屏时标题栏默认收起，点一下才出来
  bool _barVisible = true;
  double _brightness = 1;
  double _volume = 1;
  String? _hud;
  Timer? _hudTimer;

  /// 长按期间的临时倍速
  static const _holdSpeedValue = 2.0;

  /// 用户选的基准倍速，松手后回到这个值
  double _speed = 1.0;
  bool _holding = false;

  /// 垂直手势（左亮度 / 右音量）：一次拖动只认起手那一侧，手指跨过中线也不换对象
  double? _dragStartY;
  double _dragStartValue = 1;
  bool _dragOnLeft = true;

  /// 水平手势（快进 / 倒退）：拖动中只记目标位置，抬手才真正 seek
  double? _seekStartX;
  Duration? _seekFrom;
  Duration? _seekTarget;

  /// 强制横屏 / 回到竖屏。
  /// 只把横屏「允许」掉是不够的：手机开着竖排锁定时系统不会自己转。
  /// 另外 iOS 16+ 上如果一次就请求「左右横屏都允许」，而手机正竖着拿，
  /// 系统会等一个和姿势匹配的方向，结果就是不转——所以先钉死一个方向，
  /// 转过去之后再放开另一个，这样翻转手机也能跟着翻。
  Future<void> _toggleFullscreen() async {
    if (!_landscape) {
      setState(() {
        _landscape = true;
        _barVisible = false; // 全屏不展示标题，点击才出
      });
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (!mounted || !_landscape) return;
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      setState(() {
        _landscape = false;
        _barVisible = true;
      });
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  /// 换源：用当前片名去其它启用的视频源里搜，选中后按集号对齐到同一集
  Future<void> _openSourceSwitch() async {
    final candidates = _store.sources
        .where(
          (s) => s.enabled && s.kind == SourceKind.video && s.id != _source.id,
        )
        .toList();
    if (candidates.isEmpty) return;
    final picked =
        await showModalBottomSheet<({MediaSource source, String url})>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          barrierColor: Colors.black.withValues(alpha: 0.35),
          builder: (_) => GlassSheet(
            child: _SourceSwitchSheet(
              engine: _engine,
              sources: candidates,
              title: _detail.title,
            ),
          ),
        );
    if (picked == null || !mounted) return;
    await _applySwitch(picked.source, picked.url);
  }

  Future<void> _applySwitch(MediaSource target, String detailUrl) async {
    final t = L.of(context)!;
    // 换之前先把进度和时长落在旧源上
    _saveProgress(force: true);
    _flushSpent();
    late final DramaDetail next;
    try {
      next = await _engine.detail(
        target,
        detailUrl,
        fallbackTitle: _detail.title,
        fallbackCover: _detail.cover,
      );
    } catch (_) {
      if (mounted) _toast(t.switchFailed);
      return;
    }
    if (!mounted) return;
    if (next.episodes.isEmpty) {
      _toast(t.switchFailed);
      return;
    }
    final ep = _alignEpisode(next, _episode, _detail.episodes);
    final old = _video;
    _video = null;
    old?.removeListener(_onVideoTick);
    await old?.dispose();
    if (!mounted) return;
    setState(() {
      _source = target;
      _detail = next;
      _episode = ep;
      _web = null;
      _sniffed.clear();
      _injected = false;
      _starting = false;
      _recordRestored = false;
      _currentUrl = ep.url;
      _error = null;
      _phase = _Phase.starting;
    });
    _toast(t.switchDone(target.name));
    unawaited(_boot());
  }

  /// 换源后对齐集数：先按集名完全相同，再按集名里的序号，最后按原位置
  Episode _alignEpisode(DramaDetail next, Episode old, List<Episode> oldList) {
    final eps = next.episodes;
    final exact = eps.indexWhere((e) => e.name.trim() == old.name.trim());
    if (exact >= 0) return eps[exact];
    final no = _episodeNumber(old.name);
    if (no != null) {
      final byNo = eps.indexWhere((e) => _episodeNumber(e.name) == no);
      if (byNo >= 0) return eps[byNo];
    }
    final pos = oldList.indexWhere((e) => e.url == old.url);
    if (pos >= 0 && pos < eps.length) return eps[pos];
    return eps.first;
  }

  static int? _episodeNumber(String name) {
    final m = RegExp(r'\d+').firstMatch(name);
    return m == null ? null : int.tryParse(m.group(0)!);
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 2)),
    );
  }

  @override
  void initState() {
    super.initState();
    _store = context.read<AppStore>();
    WidgetsBinding.instance.addObserver(this);
    _spent.start();
    _currentUrl = _episode.url;
    // 竖屏进页面，横竖屏只由控制条上的全屏按钮决定，不跟手机姿势走
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
    _boot();
  }

  final Stopwatch _spent = Stopwatch();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _spent.start();
    } else {
      _flushSpent();
      // 切走时长按手势收不到抬起事件，别让倍速留在 2×
      _holdSpeed(false);
    }
  }

  void _flushSpent() {
    final d = _spent.elapsed;
    _spent.reset();
    if (d.inSeconds < 5) return;
    _store.addSpent(
      SourceKind.video,
      _source.id,
      _detail.pageUrl,
      _detail.title,
      d,
    );
  }

  @override
  void dispose() {
    _hudTimer?.cancel();
    _flushSpent();
    WidgetsBinding.instance.removeObserver(this);
    _saveProgress(force: true);
    _video?.removeListener(_onVideoTick);
    _video?.dispose();
    _engine.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
    super.dispose();
  }

  Future<void> _boot() async {
    // 采集接口给的常常就是 m3u8 直链，不用再开 WebView 嗅探
    if (!widget.webOnly && _isVideoFile(_episode.url)) {
      if (await _startVideo(_episode.url)) return;
    }
    if (!widget.webOnly && _source.play.isDirect) {
      try {
        final url = await _engine.directPlayUrl(_source, _episode.url);
        if (url != null && await _startVideo(url)) return;
      } catch (_) {
        // 抓直链失败就退回网页嗅探
      }
    }
    if (!mounted) return;
    _startWeb();
  }

  static bool _isVideoFile(String url) => RegExp(
    r'\.(m3u8|mp4|flv|mpd)(\?|#|$)',
    caseSensitive: false,
  ).hasMatch(url);

  void _startWeb() {
    final t = L.of(context)!;
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..addJavaScriptChannel('ZgSnoop', onMessageReceived: _onSniffed)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) {
            _currentUrl = url;
            _injected = false;
          },
          onProgress: (_) {
            if (!_injected) _inject();
          },
          onPageFinished: (_) {
            if (!_injected) _inject();
          },
          onWebResourceError: (e) {
            if (e.isForMainFrame ?? false) {
              setState(() {
                _phase = _Phase.failed;
                _error = t.webLoadFailed(e.description);
              });
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(_episode.url), headers: _source.headers);

    setState(() {
      _web = controller;
      _phase = _Phase.sniffing;
    });
  }

  Future<void> _inject() async {
    _injected = true;
    try {
      await _web?.runJavaScript(kSniffScript);
    } catch (_) {
      _injected = false;
    }
  }

  /// 网页嗅探不出来时的逃生口：交给系统浏览器
  Future<void> _openExternal() async {
    final uri = Uri.tryParse(_episode.url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  void _onSniffed(JavaScriptMessage message) {
    final raw = message.message.trim();
    if (raw.isEmpty || _sniffed.contains(raw)) return;
    _sniffed.add(raw);

    var resolved = raw;
    if (!raw.startsWith('http://') && !raw.startsWith('https://')) {
      try {
        resolved = Uri.parse(_currentUrl).resolve(raw).toString();
      } catch (_) {
        return;
      }
    }
    if (_phase == _Phase.sniffing) _startVideo(resolved);
  }

  Future<bool> _startVideo(String url) async {
    if (_starting) return false;
    _starting = true;
    setState(() {
      _phase = _Phase.starting;
      _error = null;
    });

    final controller = VideoPlayerController.networkUrl(
      Uri.parse(url),
      httpHeaders: {
        'User-Agent': kDefaultUserAgent,
        'Referer': _episode.url,
        ..._source.headers,
      },
    );

    try {
      await controller.initialize().timeout(const Duration(seconds: 20));
      await controller.play();
      if (!mounted) {
        await controller.dispose();
        return false;
      }
      controller.addListener(_onVideoTick);
      setState(() {
        _video = controller;
        _phase = _Phase.playing;
      });
      _restoreProgress();
      _saveProgress(force: true);
      _starting = false;
      return true;
    } catch (e) {
      await controller.dispose();
      if (mounted) {
        setState(() {
          _phase = _web != null ? _Phase.sniffing : _Phase.failed;
          if (_web == null) _error = L.of(context)!.playFailed('$e');
        });
      }
      _starting = false;
      return false;
    }
  }

  void _restoreProgress() {
    if (_recordRestored) return;
    _recordRestored = true;
    final record = _store.findWatch(_source.id, _detail.pageUrl);
    if (record != null && record.episodeName == _episode.name) {
      final pos = record.position;
      if (pos.inSeconds > 5) _video?.seekTo(pos);
    }
  }

  void _onVideoTick() {
    final v = _video?.value;
    if (v == null || !v.isInitialized) return;
    // 缓冲、后台恢复这类事件会把原生播放速率打回 1.0，按住期间要补回来，
    // 否则长按只快那么一下（position 定时器 500ms 一跳，这里最晚半秒内纠回来）
    if (_holding && v.playbackSpeed != _holdSpeedValue) {
      _video?.setPlaybackSpeed(_holdSpeedValue);
    }
    final now = DateTime.now();
    if (now.difference(_lastSaved) < const Duration(seconds: 8)) return;
    _lastSaved = now;
    _saveProgress();
  }

  void _saveProgress({bool force = false}) {
    final v = _video?.value;
    if (v == null || !v.isInitialized) return;
    if (!force && v.position.inSeconds < 3) return;
    final prev = _store.findWatch(_source.id, _detail.pageUrl);
    _store.upsertWatch(
      WatchRecord(
        sourceId: _source.id,
        sourceName: _source.name,
        title: _detail.title,
        detailUrl: _detail.pageUrl,
        cover: prev?.cover ?? _detail.cover,
        episodeName: _episode.name,
        episodeUrl: _episode.url,
        position: v.position,
        duration: v.duration,
        totalEpisodes: _detail.episodes.length,
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<void> _downloadEpisode() async {
    final t = L.of(context)!;
    final url = _currentUrl;
    if (url.isEmpty) return;
    await DownloadManager.instance.enqueueVideo(
      source: _source,
      title: _detail.title,
      episode: _episode.name,
      mediaUrl: url,
      pageUrl: _detail.pageUrl,
      cover: _detail.cover,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(t.downloadQueued),
        action: SnackBarAction(
          label: t.downloads,
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const DownloadsPage()),
          ),
        ),
      ),
    );
  }

  void _showHud(String text) {
    if (_hud != text) setState(() => _hud = text);
    _hudTimer?.cancel();
    _hudTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _hud = null);
    });
  }

  void _clearHud() {
    _hudTimer?.cancel();
    if (_hud != null) setState(() => _hud = null);
  }

  // ── 垂直：左半屏亮度、右半屏音量 ──────────────────────────────
  void _onVerticalStart(DragStartDetails d, double width) {
    _dragOnLeft = d.localPosition.dx < width / 2;
    _dragStartY = d.localPosition.dy;
    // 音量以播放器实际值为准：中途点过静音也不会从错的位置起算
    _dragStartValue = _dragOnLeft
        ? _brightness
        : (_video?.value.volume ?? _volume);
  }

  void _onVerticalUpdate(DragUpdateDetails d) {
    final start = _dragStartY;
    if (start == null) return;
    final dy =
        (start - d.localPosition.dy) /
        (MediaQuery.sizeOf(context).height * 0.5);
    final v = (_dragStartValue + dy).clamp(0.0, 1.0);
    setState(() {
      if (_dragOnLeft) {
        _brightness = v;
      } else {
        _volume = v;
        _video?.setVolume(v);
      }
    });
    _showHud(
      _dragOnLeft ? '亮度 ${(v * 100).round()}%' : '音量 ${(v * 100).round()}%',
    );
  }

  // ── 水平：右滑快进、左滑倒退 ─────────────────────────────────
  void _onSeekStart(DragStartDetails d) {
    final v = _video?.value;
    if (v == null || !v.isInitialized || v.duration <= Duration.zero) return;
    _seekStartX = d.localPosition.dx;
    _seekFrom = v.position;
    _seekTarget = null;
  }

  void _onSeekUpdate(DragUpdateDetails d, double width) {
    final startX = _seekStartX;
    final from = _seekFrom;
    final v = _video?.value;
    if (startX == null || from == null || v == null) return;
    final total = v.duration.inMilliseconds;
    if (total <= 0) return;
    // 整屏宽 ≈ 片长的 1/5：短剧不会一划到底，长片也不至于半秒跳出去几分钟
    final span = (total * 0.2).clamp(15000, 180000).toDouble();
    final dx = d.localPosition.dx - startX;
    final ms = (from.inMilliseconds + dx / width * span)
        .clamp(0, total)
        .round();
    final target = Duration(milliseconds: ms);
    _seekTarget = target;
    _showHud('${target > from ? '快进' : '倒退'} ${_Controls._fmt(target)}');
  }

  void _onSeekEnd([DragEndDetails? _]) {
    final target = _seekTarget;
    _seekStartX = null;
    _seekFrom = null;
    _seekTarget = null;
    if (target == null) return;
    if (target != _video?.value.position) _video?.seekTo(target);
  }

  /// 长按：按住期间一直 2×，松手回到用户选的倍速
  void _holdSpeed(bool on) {
    final v = _video;
    if (v == null || on == _holding) return;
    _holding = on;
    v.setPlaybackSpeed(on ? _holdSpeedValue : _speed);
    if (on) {
      _showHud('${_holdSpeedValue.toStringAsFixed(1)}× 倍速');
    } else {
      _clearHud();
    }
  }

  void _setSpeed(double speed) {
    _speed = speed;
    _video?.setPlaybackSpeed(_holding ? _holdSpeedValue : speed);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    // 手势只在真播放时挂上：网页嗅探阶段别去抢 WebView 的滚动
    final playing = _phase == _Phase.playing;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: Listener(
              // 兜底：任何一根手指抬起都撤销长按倍速，免得手势回调丢了卡在 2×
              onPointerUp: (_) => _holdSpeed(false),
              onPointerCancel: (_) => _holdSpeed(false),
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onLongPressStart: playing ? (_) => _holdSpeed(true) : null,
                onLongPressEnd: playing ? (_) => _holdSpeed(false) : null,
                onLongPressCancel: playing ? () => _holdSpeed(false) : null,
                onVerticalDragStart: playing
                    ? (d) => _onVerticalStart(d, width)
                    : null,
                onVerticalDragUpdate: playing ? _onVerticalUpdate : null,
                onHorizontalDragStart: playing ? _onSeekStart : null,
                onHorizontalDragUpdate: playing
                    ? (d) => _onSeekUpdate(d, width)
                    : null,
                onHorizontalDragEnd: playing ? _onSeekEnd : null,
                onHorizontalDragCancel: playing ? _onSeekEnd : null,
                child: _body(),
              ),
            ),
          ),
          // 黑色蒙版模拟亮度，避免再申请系统亮度权限
          if (_brightness < 1)
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withValues(
                    alpha: (1 - _brightness) * 0.72,
                  ),
                ),
              ),
            ),
          if (_barVisible)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _TopBar(
                title: _detail.title,
                episode: _episode.name,
                onBack: () => Navigator.maybePop(context),
                onDownload: _phase == _Phase.playing && _currentUrl.isNotEmpty
                    ? _downloadEpisode
                    : null,
              ),
            ),
          if (_hud != null)
            Positioned(
              top: MediaQuery.paddingOf(context).top + 64,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _hud!,
                      style: const TextStyle(fontSize: 12, color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
          if (_phase == _Phase.sniffing)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _SniffHint(onOpenWeb: _openExternal),
            ),
        ],
      ),
    );
  }

  Widget _body() {
    final t = L.of(context)!;
    switch (_phase) {
      case _Phase.playing:
        return _VideoView(
          controller: _video!,
          isFullscreen: _landscape,
          speed: _speed,
          onSpeedChanged: _setSpeed,
          onToggleFullscreen: _toggleFullscreen,
          canSwitchSource: _store.sources.any(
            (s) =>
                s.enabled && s.kind == SourceKind.video && s.id != _source.id,
          ),
          onSwitchSource: _openSourceSwitch,
          onControlsChanged: (visible) {
            if (_landscape && _barVisible != visible) {
              setState(() => _barVisible = visible);
            }
          },
        );
      case _Phase.starting:
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.primary,
                ),
              ),
              SizedBox(height: 16),
              Text(
                t.preparePlaying,
                style: TextStyle(fontSize: 13, color: Colors.white54),
              ),
            ],
          ),
        );
      case _Phase.failed:
        return _FailedView(
          error: _error ?? t.somethingWrong,
          onOpenWeb: _openExternal,
          onRetry: () {
            setState(() {
              _phase = _Phase.sniffing;
              _error = null;
              _injected = false;
            });
            if (_web != null) {
              _inject();
            } else {
              _startWeb();
            }
          },
        );
      case _Phase.sniffing:
        final web = _web;
        if (web == null) {
          return Center(
            child: SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.primary,
              ),
            ),
          );
        }
        return WebViewWidget(controller: web);
    }
  }
}

class _VideoView extends StatefulWidget {
  const _VideoView({
    required this.controller,
    required this.isFullscreen,
    required this.speed,
    required this.onSpeedChanged,
    required this.onToggleFullscreen,
    required this.canSwitchSource,
    required this.onSwitchSource,
    this.onControlsChanged,
  });

  final VideoPlayerController controller;
  final bool isFullscreen;

  /// 用户选的基准倍速（长按临时 2× 不算在内）
  final double speed;
  final ValueChanged<double> onSpeedChanged;
  final VoidCallback onToggleFullscreen;
  final bool canSwitchSource;
  final VoidCallback onSwitchSource;

  /// 控件显隐变化时通知外层，让标题栏跟着一起出现/收起
  final ValueChanged<bool>? onControlsChanged;

  @override
  State<_VideoView> createState() => _VideoViewState();
}

class _VideoViewState extends State<_VideoView> {
  bool _controlsVisible = true;
  Timer? _hideTimer;

  /// 倍速菜单开着时不计时隐藏，不然选完倍速控件已经淡出去了
  bool _pickerOpen = false;

  @override
  void initState() {
    super.initState();
    _scheduleHide();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  void _toggleControls() {
    final next = !_controlsVisible;
    setState(() => _controlsVisible = next);
    widget.onControlsChanged?.call(next);
    _scheduleHide();
  }

  @override
  void didUpdateWidget(covariant _VideoView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 刚进全屏：控件先收起，点一下才和标题一起出来
    if (widget.isFullscreen && !oldWidget.isFullscreen) {
      setState(() => _controlsVisible = false);
      widget.onControlsChanged?.call(false);
    }
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    if (!_controlsVisible || _pickerOpen) return;
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (!mounted) return;
      setState(() => _controlsVisible = false);
      widget.onControlsChanged?.call(false);
    });
  }

  void _onPickerOpenChanged(bool open) {
    _pickerOpen = open;
    if (open) {
      _hideTimer?.cancel();
    } else {
      _scheduleHide();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context)!;
    final v = widget.controller.value;

    return Stack(
      fit: StackFit.expand,
      children: [
        Center(
          child: AspectRatio(
            aspectRatio: (v.aspectRatio.isFinite && v.aspectRatio > 0)
                ? v.aspectRatio
                : 16 / 9,
            child: VideoPlayer(widget.controller),
          ),
        ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _toggleControls,
          child: AnimatedOpacity(
            opacity: _controlsVisible ? 1 : 0,
            duration: const Duration(milliseconds: 200),
            child: Container(
              color: Colors.black.withValues(
                alpha: _controlsVisible ? 0.25 : 0,
              ),
              child: Stack(
                children: [
                  Center(
                    child: GestureDetector(
                      onTap: () {
                        final playing = widget.controller.value.isPlaying;
                        playing
                            ? widget.controller.pause()
                            : widget.controller.play();
                        setState(() {});
                        _scheduleHide();
                      },
                      child: Container(
                        width: 62,
                        height: 62,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.5),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          v.isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          size: 36,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    // 控制条淡出后不能再吃点击，不然点到的是看不见的按钮
                    child: IgnorePointer(
                      ignoring: !_controlsVisible,
                      child: _Controls(
                        controller: widget.controller,
                        isFullscreen: widget.isFullscreen,
                        onToggleFullscreen: widget.onToggleFullscreen,
                        canSwitchSource: widget.canSwitchSource,
                        onSwitchSource: widget.onSwitchSource,
                        speed: widget.speed,
                        onSpeedChanged: (s) {
                          widget.onSpeedChanged(s);
                          _scheduleHide();
                        },
                        onPickerOpenChanged: _onPickerOpenChanged,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.controller,
    required this.isFullscreen,
    required this.onToggleFullscreen,
    required this.canSwitchSource,
    required this.onSwitchSource,
    required this.speed,
    required this.onSpeedChanged,
    required this.onPickerOpenChanged,
  });

  final VideoPlayerController controller;
  final bool isFullscreen;
  final VoidCallback onToggleFullscreen;
  final bool canSwitchSource;
  final VoidCallback onSwitchSource;
  final double speed;
  final ValueChanged<double> onSpeedChanged;
  final ValueChanged<bool> onPickerOpenChanged;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context)!;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 26, 16, 18),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Color(0xCC000000)],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          VideoProgressIndicator(
            controller,
            allowScrubbing: true,
            padding: const EdgeInsets.symmetric(vertical: 6),
            colors: VideoProgressColors(
              playedColor: AppColors.primary,
              bufferedColor: Color(0x66FFFFFF),
              backgroundColor: Color(0x33FFFFFF),
            ),
          ),
          Row(
            children: [
              Text(
                _fmt(controller.value.position),
                style: const TextStyle(fontSize: 11.5, color: Colors.white70),
              ),
              Text(
                ' / ${_fmt(controller.value.duration)}',
                style: const TextStyle(fontSize: 11.5, color: Colors.white38),
              ),
              const Spacer(),
              if (canSwitchSource)
                _BarButton(
                  icon: Icons.swap_horiz_rounded,
                  onTap: onSwitchSource,
                ),
              _MuteButton(controller: controller),
              _SpeedButton(
                speed: speed,
                onChanged: onSpeedChanged,
                onPickerOpenChanged: onPickerOpenChanged,
              ),
              _BarButton(
                icon: isFullscreen
                    ? Icons.fullscreen_exit_rounded
                    : Icons.fullscreen_rounded,
                onTap: onToggleFullscreen,
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Icon(icon, size: 20, color: Colors.white70),
      ),
    );
  }
}

class _MuteButton extends StatefulWidget {
  const _MuteButton({required this.controller});

  final VideoPlayerController controller;

  @override
  State<_MuteButton> createState() => _MuteButtonState();
}

class _MuteButtonState extends State<_MuteButton> {
  bool _muted = false;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context)!;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        setState(() => _muted = !_muted);
        widget.controller.setVolume(_muted ? 0 : 1);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Icon(
          _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
          size: 18,
          color: _muted ? Colors.white54 : Colors.white70,
        ),
      ),
    );
  }
}

/// 倍速：点一下在按钮上方弹出候选倍速
class _SpeedButton extends StatelessWidget {
  const _SpeedButton({
    required this.speed,
    required this.onChanged,
    required this.onPickerOpenChanged,
  });

  static const _options = <double>[0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

  final double speed;
  final ValueChanged<double> onChanged;
  final ValueChanged<bool> onPickerOpenChanged;

  @override
  Widget build(BuildContext context) {
    final active = speed != 1.0;
    // Builder 只为拿按钮自己的 context，菜单要贴着它弹
    return Builder(
      builder: (ctx) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _pick(ctx),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: active
                  ? AppColors.primary.withValues(alpha: 0.18)
                  : Colors.white.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              _label(speed),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: active ? AppColors.primary : Colors.white70,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 1.0 → "1x"，0.75 → "0.75x"
  static String _label(double s) =>
      '${s.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}x';

  Future<void> _pick(BuildContext ctx) async {
    final box = ctx.findRenderObject() as RenderBox?;
    final overlay = Overlay.of(ctx).context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null) return;
    final anchor = Rect.fromPoints(
      box.localToGlobal(Offset.zero, ancestor: overlay),
      box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: overlay),
    );
    onPickerOpenChanged(true);
    final picked = await showMenu<double>(
      context: ctx,
      position: RelativeRect.fromRect(anchor, Offset.zero & overlay.size),
      color: const Color(0xF21C1C1F),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      items: [
        for (final s in _options)
          PopupMenuItem<double>(
            value: s,
            height: 38,
            child: Row(
              children: [
                Text(
                  _label(s),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: s == speed ? FontWeight.w600 : FontWeight.w400,
                    color: s == speed ? AppColors.primary : Colors.white,
                  ),
                ),
                const SizedBox(width: 12),
                if (s == speed)
                  Icon(
                    Icons.check_rounded,
                    size: 15,
                    color: AppColors.primary,
                  ),
              ],
            ),
          ),
      ],
    );
    onPickerOpenChanged(false);
    if (picked != null) onChanged(picked);
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.title,
    required this.episode,
    required this.onBack,
    this.onDownload,
  });

  final String title;
  final String episode;
  final VoidCallback onBack;
  final VoidCallback? onDownload;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context)!;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xB3000000), Colors.transparent],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 50,
          child: Row(
            children: [
              IconButton(
                onPressed: onBack,
                icon: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  size: 18,
                  color: Colors.white,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      episode,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.white54,
                      ),
                    ),
                  ],
                ),
              ),
              if (onDownload != null)
                IconButton(
                  onPressed: onDownload,
                  icon: const Icon(
                    Icons.download_rounded,
                    size: 20,
                    color: Colors.white,
                  ),
                ),
              const SizedBox(width: 4),
            ],
          ),
        ),
      ),
    );
  }
}

class _SniffHint extends StatelessWidget {
  const _SniffHint({required this.onOpenWeb});

  final VoidCallback onOpenWeb;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context)!;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 26),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Color(0xE6000000), Colors.transparent],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 1.8,
                color: Colors.white38,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                t.capturing,
                style: TextStyle(
                  fontSize: 11.5,
                  color: Colors.white54,
                  height: 1.4,
                ),
              ),
            ),
            GestureDetector(
              onTap: onOpenWeb,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.only(left: 12, top: 6, bottom: 6),
                child: Text(
                  t.openWeb,
                  style: TextStyle(fontSize: 11.5, color: Colors.white70),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FailedView extends StatelessWidget {
  const _FailedView({
    required this.error,
    required this.onRetry,
    required this.onOpenWeb,
  });

  final String error;
  final VoidCallback onRetry;
  final VoidCallback onOpenWeb;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context)!;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.wifi_tethering_error_rounded,
              size: 34,
              color: Colors.white38,
            ),
            const SizedBox(height: 16),
            Text(
              error,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12.5,
                color: Colors.white38,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton(
                  onPressed: onRetry,
                  child: Text(
                    t.retry,
                    style: TextStyle(fontSize: 14, color: AppColors.primary),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: onOpenWeb,
                  child: Text(
                    t.openWeb,
                    style: TextStyle(fontSize: 14, color: Colors.white54),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 换源面板：边搜边列，按片名相似度筛，点一条交给播放页去换
class _SourceSwitchSheet extends StatefulWidget {
  const _SourceSwitchSheet({
    required this.engine,
    required this.sources,
    required this.title,
  });

  final SourceRuleEngine engine;
  final List<MediaSource> sources;
  final String title;

  @override
  State<_SourceSwitchSheet> createState() => _SourceSwitchSheetState();
}

class _SourceSwitchSheetState extends State<_SourceSwitchSheet> {
  final _hits = <({MediaSource source, SearchResult item, double score})>[];
  var _done = 0;
  var _finished = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    await widget.engine.searchAll(
      widget.sources,
      widget.title,
      onEach: (r) {
        if (!mounted) return;
        setState(() {
          _done++;
          for (final it in r.items) {
            final score = titleScore(widget.title, it.title);
            if (score >= 0.6) {
              _hits.add((source: r.source, item: it, score: score));
            }
          }
          _hits.sort((a, b) => b.score.compareTo(a.score));
        });
      },
    );
    if (mounted) setState(() => _finished = true);
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context)!;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.62,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 14),
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.divider,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 8, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    t.switchSource,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, size: 20),
                  color: AppColors.textTertiary,
                ),
              ],
            ),
          ),
          if (_hits.isEmpty)
            _empty(t)
          else
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 8),
                itemCount: _hits.length,
                itemBuilder: (_, i) => _row(_hits[i]),
              ),
            ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  Widget _empty(L t) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 34),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (!_finished) ...[
            SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(
                strokeWidth: 1.8,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '${t.switchSearching} $_done/${widget.sources.length}',
              style: TextStyle(fontSize: 12.5, color: AppColors.textTertiary),
            ),
          ] else
            Text(
              t.switchEmpty,
              style: TextStyle(fontSize: 12.5, color: AppColors.textTertiary),
            ),
        ],
      ),
    );
  }

  Widget _row(({MediaSource source, SearchResult item, double score}) hit) {
    final sub = [
      hit.source.name,
      if ((hit.item.remark ?? '').trim().isNotEmpty) hit.item.remark!.trim(),
    ].join(' · ');
    return InkWell(
      onTap: () =>
          Navigator.pop(context, (source: hit.source, url: hit.item.url)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 14, 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hit.item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      height: 1.3,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: AppColors.textTertiary,
            ),
          ],
        ),
      ),
    );
  }
}

/// 片名相似度 0~1：去掉标点空格后比较，包含关系给高分，其余按最长公共子序列比例
double titleScore(String a, String b) {
  final x = _normTitle(a);
  final y = _normTitle(b);
  if (x.isEmpty || y.isEmpty) return 0;
  if (x == y) return 1;
  final short = x.length < y.length ? x.length : y.length;
  final long = x.length < y.length ? y.length : x.length;
  if (x.contains(y) || y.contains(x)) {
    return 0.6 + 0.3 * short / long;
  }
  return _lcs(x, y) / long;
}

String _normTitle(String s) =>
    s.replaceAll(RegExp(r'[\s\p{P}\p{S}]', unicode: true), '').toLowerCase();

int _lcs(String a, String b) {
  final prev = List<int>.filled(b.length + 1, 0);
  for (var i = 1; i <= a.length; i++) {
    var diag = 0;
    for (var j = 1; j <= b.length; j++) {
      final tmp = prev[j];
      prev[j] = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1)
          ? diag + 1
          : (prev[j] > prev[j - 1] ? prev[j] : prev[j - 1]);
      diag = tmp;
    }
  }
  return prev[b.length];
}
