import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/drama.dart';
import '../models/media_source.dart';
import '../services/comic_cache.dart';
import '../services/rule_engine.dart';
import '../services/store.dart';

/// 漫画看图器：一话内左右翻页、双指缩放，记住看到第几页。
/// 和小说阅读器完全独立，进度按 SourceKind.comic 存，不进阅读 / 观看时长。
class GalleryPage extends StatefulWidget {
  const GalleryPage({
    super.key,
    required this.source,
    required this.book,
    required this.startIndex,
  });

  final MediaSource source;
  final DramaDetail book;
  final int startIndex;

  @override
  State<GalleryPage> createState() => _GalleryPageState();
}

class _GalleryPageState extends State<GalleryPage> with WidgetsBindingObserver {
  final _engine = SourceRuleEngine();
  final _page = PageController();
  final _spent = Stopwatch();

  late final AppStore _store;
  late int _index;
  int _pageIndex = 0;

  ComicGallery? _gallery;
  bool _loading = true;
  String? _error;
  bool _noImages = false;
  bool _showControls = false;
  DateTime _lastSaved = DateTime.fromMillisecondsSinceEpoch(0);

  List<Episode> get _chapters => widget.book.episodes;

  @override
  void initState() {
    super.initState();
    _store = context.read<AppStore>();
    WidgetsBinding.instance.addObserver(this);
    _spent.start();
    _index = widget.startIndex.clamp(0, (_chapters.length - 1).clamp(0, 9999));
    _page.addListener(_onPageChanged);
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _spent.start();
    } else {
      _flushSpent();
    }
  }

  void _flushSpent() {
    final d = _spent.elapsed;
    _spent.reset();
    if (d.inSeconds < 5) return;
    _store.addSpent(
      SourceKind.comic,
      widget.source.id,
      widget.book.pageUrl,
      widget.book.title,
      d,
    );
  }

  @override
  void dispose() {
    _flushSpent();
    WidgetsBinding.instance.removeObserver(this);
    _page.removeListener(_onPageChanged);
    _saveProgress();
    _page.dispose();
    _engine.dispose();
    super.dispose();
  }

  /// 图片请求的头：站点自定义头优先，没配 Referer 就用源站首页兜底防盗链
  Map<String, String> get _imageHeaders => {
    'User-Agent': kDefaultUserAgent,
    'Referer': widget.source.baseUrl,
    ...widget.source.headers,
  };

  Future<void> _load() async {
    if (_chapters.isEmpty) {
      setState(() {
        _loading = false;
        _noImages = true;
        _error = null;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _noImages = false;
    });

    final ep = _chapters[_index];
    final cached = await ComicCache.read(
      widget.source.id,
      widget.book.pageUrl,
      _index,
    );
    if (cached != null && cached.images.isNotEmpty) {
      if (!mounted) return;
      setState(() {
        _gallery = cached;
        _loading = false;
      });
      _restorePage();
      return;
    }

    try {
      final g = await _engine.gallery(
        widget.source,
        ep.url,
        fallbackTitle: ep.name,
      );
      await ComicCache.write(widget.source.id, widget.book.pageUrl, _index, g);
      if (!mounted) return;
      setState(() {
        _gallery = g;
        _loading = false;
        _noImages = g.isEmpty;
      });
      _restorePage();
      _saveProgress();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  /// 同一话重进时回到上次那张图。position 存页码，不复用小说的滚动偏移。
  void _restorePage() {
    final images = _gallery?.images.length ?? 0;
    if (images == 0) return;
    final rec = _store.findWatch(widget.source.id, widget.book.pageUrl);
    if (rec == null || rec.kind != SourceKind.comic) return;
    if (rec.chapterIndex != _index) return;
    final page = rec.position.inMilliseconds;
    if (page <= 0 || page >= images) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_page.hasClients) _page.jumpToPage(page);
    });
  }

  void _onPageChanged() {
    if (!_page.hasClients) return;
    final now = DateTime.now();
    if (now.difference(_lastSaved) < const Duration(seconds: 4)) return;
    _lastSaved = now;
    _saveProgress();
  }

  void _saveProgress() {
    final g = _gallery;
    if (g == null || g.isEmpty || _chapters.isEmpty) return;
    var page = (_page.hasClients ? _page.page : null)?.round() ?? 0;
    if (page < 0 || page >= g.images.length) page = _pageIndex;
    final ep = _chapters[_index];
    _store.upsertWatch(
      WatchRecord(
        sourceId: widget.source.id,
        sourceName: widget.source.name,
        title: widget.book.title,
        detailUrl: widget.book.pageUrl,
        cover: widget.book.cover,
        episodeName: ep.name,
        episodeUrl: ep.url,
        position: Duration(milliseconds: page.clamp(0, g.images.length - 1)),
        totalEpisodes: _chapters.length,
        kind: SourceKind.comic,
        chapterIndex: _index,
        updatedAt: DateTime.now(),
      ),
    );
  }

  void _jumpTo(int index) {
    if (index < 0 || index >= _chapters.length || index == _index) return;
    _saveProgress();
    setState(() {
      _index = index;
      _gallery = null;
      _pageIndex = 0;
    });
    if (_page.hasClients) _page.jumpToPage(0);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context)!;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            Positioned.fill(child: _body(t)),
            if (_showControls) ...[_topBar(t), _bottomBar(t)],
          ],
        ),
      ),
    );
  }

  Widget _body(L t) {
    if (_loading) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
        ),
      );
    }
    if (_error != null || _noImages || _gallery == null || _gallery!.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _noImages || (_gallery?.isEmpty ?? false)
                    ? t.comicNoImages
                    : (_error ?? ''),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: Colors.white70),
              ),
              if (_noImages || (_gallery?.isEmpty ?? false)) ...[
                const SizedBox(height: 6),
                Text(
                  t.comicRuleHint,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11, color: Colors.white38),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(
                    onPressed: _load,
                    child: Text(
                      t.retry,
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                  if (_index + 1 < _chapters.length) ...[
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () => _jumpTo(_index + 1),
                      child: Text(
                        t.nextChapter,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      );
    }

    final images = _gallery!.images;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => setState(() => _showControls = !_showControls),
      child: PageView.builder(
        controller: _page,
        itemCount: images.length,
        onPageChanged: (i) {
          setState(() => _pageIndex = i);
          _saveProgress();
          _prefetch(i + 1);
        },
        itemBuilder: (_, i) => _ImagePage(
          url: images[i],
          headers: _imageHeaders,
          index: i,
          total: images.length,
        ),
      ),
    );
  }

  /// 预取下一张，翻页时不至于白屏
  void _prefetch(int index) {
    final images = _gallery?.images;
    if (images == null || index < 0 || index >= images.length) return;
    unawaited(
      precacheImage(
        NetworkImage(images[index], headers: _imageHeaders),
        context,
      ).catchError((_) {}),
    );
  }

  Widget _topBar(L t) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.black87, Colors.transparent],
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: SizedBox(
                height: 52,
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.maybePop(context),
                      icon: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 18,
                        color: Colors.white,
                      ),
                    ),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.book.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                          if (_chapters.isNotEmpty)
                            Text(
                              _chapters[_index].name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.white70,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bottomBar(L t) {
    final total = _gallery?.images.length ?? 0;
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [Colors.black87, Colors.transparent],
              ),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 18, 8, 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _barButton(
                      Icons.skip_previous_rounded,
                      t.prevChapter,
                      _index > 0 ? () => _jumpTo(_index - 1) : null,
                    ),
                    Text(
                      total == 0 ? '' : '${_pageIndex + 1} / $total',
                      style: const TextStyle(fontSize: 13, color: Colors.white),
                    ),
                    _barButton(
                      Icons.skip_next_rounded,
                      t.nextChapter,
                      _index + 1 < _chapters.length
                          ? () => _jumpTo(_index + 1)
                          : null,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _barButton(IconData icon, String label, VoidCallback? onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 22,
              color: onTap == null ? Colors.white30 : Colors.white,
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                color: onTap == null ? Colors.white30 : Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 单张图：双指缩放，双击复位；加载失败给个可点的占位
class _ImagePage extends StatefulWidget {
  const _ImagePage({
    required this.url,
    required this.headers,
    required this.index,
    required this.total,
  });

  final String url;
  final Map<String, String> headers;
  final int index;
  final int total;

  @override
  State<_ImagePage> createState() => _ImagePageState();
}

class _ImagePageState extends State<_ImagePage> {
  final _ctrl = TransformationController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTap: () => _ctrl.value = Matrix4.identity(),
      child: InteractiveViewer(
        transformationController: _ctrl,
        maxScale: 4,
        minScale: 1,
        child: Center(
          child: CachedNetworkImage(
            imageUrl: widget.url,
            httpHeaders: widget.headers,
            fit: BoxFit.contain,
            placeholder: (_, _) => const Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white54,
              ),
            ),
            errorWidget: (_, _, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.broken_image_outlined, color: Colors.white54),
                Text(
                  '${widget.index + 1} / ${widget.total}',
                  style: const TextStyle(fontSize: 11, color: Colors.white54),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
