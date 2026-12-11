import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/drama.dart';
import '../models/media_source.dart';
import '../services/novel_cache.dart';
import '../services/rule_engine.dart';
import '../services/store.dart';
import '../reader/reader_bgs.dart';
import 'reader_background_page.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../widgets/glass.dart';

/// 小说阅读器：抓一章正文 → 分段排版 → 记住读到哪。
class ReaderPage extends StatefulWidget {
  const ReaderPage({
    super.key,
    required this.source,
    required this.book,
    required this.startIndex,
  });

  final MediaSource source;
  final DramaDetail book;
  final int startIndex;

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> with WidgetsBindingObserver {
  final _engine = SourceRuleEngine();
  final _scroll = ScrollController();
  final _pageCtrl = PageController();

  /// 当前停在页流的第几页（跨章）
  int _flatIndex = 0;

  late final AppStore _store;
  late int _index;

  ChapterContent? _content;
  bool _loading = true;
  bool _fromCache = false;
  bool _showControls = false;
  bool _restored = false;
  int _cachedCount = 0;
  bool _caching = false;
  int _cacheDone = 0;

  /// 分页模式：当前章 + 相邻章的正文都切成页，按章节顺序拼成一条页流。
  /// 这样读到章末能顺着翻进下一章，不用退回去点「下一章」。
  bool _pagedMode = false;
  final Map<int, String> _chapterText = {};
  final Map<int, List<String>> _chapterPages = {};
  final Map<int, int> _chapterStart = {};
  List<_ReaderPageText> _flatPages = const [];
  int? _pendingPage;
  /// 硬换章时 +1；异步回来的旧结果看到代数变了就丢掉
  int _epoch = 0;
  Size? _pagedSize;
  double? _pagedFont;
  double? _pagedLine;

  late double _fontSize;
  late double _lineHeight;
  late ReaderBg _bg;
  final Set<int> _prefetched = {};
  final Stopwatch _spent = Stopwatch();
  DateTime _lastSaved = DateTime.fromMillisecondsSinceEpoch(0);

  List<Episode> get _chapters => widget.book.episodes;

  @override
  void initState() {
    super.initState();
    _store = context.read<AppStore>();
    WidgetsBinding.instance.addObserver(this);
    _spent.start();
    final rp = _store.readerPrefs;
    _fontSize = (rp['font'] as num?)?.toDouble() ?? 18;
    _lineHeight = (rp['line'] as num?)?.toDouble() ?? 1.95;
    _pagedMode = rp['paged'] as bool? ?? false;
    final legacy = (rp['theme'] as num?)?.toInt() ?? (AppColors.isDark ? 0 : 2);
    _bg = readerBgById(rp['bg'] as String?) ?? readerBgForLegacyIndex(legacy);
    _index = widget.startIndex.clamp(0, (_chapters.length - 1).clamp(0, 9999));
    _scroll.addListener(_onScroll);
    _refreshCacheCount();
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
      SourceKind.novel,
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
    _saveProgress();
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _pageCtrl.dispose();
    _engine.dispose();
    super.dispose();
  }

  void _onScroll() {
    final now = DateTime.now();
    if (now.difference(_lastSaved) < const Duration(seconds: 4)) return;
    _lastSaved = now;
    _saveProgress();
  }

  Future<void> _load({bool keepVisible = false}) async {
    if (_chapters.isEmpty) {
      setState(() {
        _loading = false;
        _noChapterList = true;
        _error = null;
      });
      return;
    }
    final epoch = _epoch;
    final want = _index;
    setState(() {
      _noChapterList = false;
      _error = null;
    });
    final chapter = _chapters[want];

    // 先看本地缓存，命中就直接出，不闪 loading
    final cached = await NovelCache.read(
      widget.source.id,
      widget.book.pageUrl,
      want,
    );
    if (epoch != _epoch) return;
    if (cached != null) {
      if (!mounted) return;
      setState(() {
        _content = cached;
        _loading = false;
        _fromCache = true;
      });
      if (_pagedMode && !keepVisible) _armPaged(cached);
      if (_pagedMode) _ensureAhead();
      _restorePosition();
      unawaited(_prefetchAround(want));
      return;
    }
    if (!keepVisible) {
      setState(() {
        _loading = true;
        _content = null;
      });
    }

    try {
      final c = await _engine.chapter(
        widget.source,
        chapter.url,
        fallbackTitle: chapter.name,
      );
      if (epoch != _epoch) return;
      await NovelCache.write(widget.source.id, widget.book.pageUrl, want, c);
      if (!mounted || epoch != _epoch) return;
      setState(() {
        _content = c;
        _loading = false;
        _fromCache = false;
      });
      if (_pagedMode && !keepVisible) _armPaged(c);
      if (_pagedMode) _ensureAhead();
      _restorePosition();
      _saveProgress();
      _refreshCacheCount();
      unawaited(_prefetchAround(want));
    } catch (e) {
      if (!mounted || epoch != _epoch) return;
      // 跨章翻页时这一章其实已经在页流里了，同步失败就静默，别把正文换掉
      if (keepVisible) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  String? _error;

  /// 源里没解析出章节列表：文案要按当前语言在 build 里取，这里只记状态
  bool _noChapterList = false;

  Future<void> _refreshCacheCount() async {
    final set = await NovelCache.cachedIndexes(
      widget.source.id,
      widget.book.pageUrl,
    );
    if (!mounted) return;
    setState(() => _cachedCount = set.length);
  }

  /// 顺序抓整本，章与章之间留点间隔，别把源站打挂
  /// 当前章节前后各预取 5 章，翻页时直接命中本地
  Future<void> _prefetchAround(int center) async {
    for (var d = 1; d <= 5; d++) {
      for (final i in [center - d, center + d]) {
        if (i < 0 || i >= _chapters.length) continue;
        if (!_prefetched.add(i)) continue;
        try {
          final cached = await NovelCache.read(
            widget.source.id,
            widget.book.pageUrl,
            i,
          );
          if (cached != null) continue;
          final c = await _engine.chapter(
            widget.source,
            _chapters[i].url,
            fallbackTitle: _chapters[i].name,
          );
          await NovelCache.write(widget.source.id, widget.book.pageUrl, i, c);
        } catch (_) {
          // 预取失败不影响当前阅读
        }
      }
    }
    _refreshCacheCount();
    if (mounted) setState(() {});
  }

  Future<void> _cacheAll() async {
    if (_caching) return;
    Navigator.maybePop(context);
    setState(() {
      _caching = true;
      _cacheDone = 0;
    });
    for (var i = 0; i < _chapters.length; i++) {
      if (!mounted || !_caching) return;
      final already = await NovelCache.read(
        widget.source.id,
        widget.book.pageUrl,
        i,
      );
      if (already == null) {
        try {
          final c = await _engine.chapter(
            widget.source,
            _chapters[i].url,
            fallbackTitle: _chapters[i].name,
          );
          await NovelCache.write(widget.source.id, widget.book.pageUrl, i, c);
          await Future.delayed(const Duration(milliseconds: 200));
        } catch (_) {
          // 单章失败跳过，不影响整体
        }
      }
      if (!mounted) return;
      setState(() => _cacheDone = i + 1);
    }
    if (!mounted) return;
    setState(() => _caching = false);
    _refreshCacheCount();
  }

  void _restorePosition() {
    final record = _store.findWatch(widget.source.id, widget.book.pageUrl);
    if (record == null || record.kind != SourceKind.novel) return;
    if (record.chapterIndex != _index) return;
    final offset = record.position.inMilliseconds.toDouble();
    if (offset < 50 || _restored) return;
    _restored = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final max = _scroll.position.maxScrollExtent;
      _scroll.jumpTo(offset.clamp(0, max));
    });
  }

  void _saveProgress() {
    if (_content == null || _chapters.isEmpty) return;
    final offset = _scroll.hasClients ? _scroll.offset : 0.0;
    final chapter = _chapters[_index];
    _store.upsertWatch(
      WatchRecord(
        sourceId: widget.source.id,
        sourceName: widget.source.name,
        title: widget.book.title,
        detailUrl: widget.book.pageUrl,
        cover: widget.book.cover,
        episodeName: chapter.name,
        episodeUrl: chapter.url,
        position: Duration(milliseconds: offset.round()),
        totalEpisodes: _chapters.length,
        kind: SourceKind.novel,
        chapterIndex: _index,
        updatedAt: DateTime.now(),
      ),
    );
  }

  void _jumpTo(int index, {bool toLastPage = false}) {
    if (index < 0 || index >= _chapters.length || index == _index) return;
    _saveProgress();
    _epoch++;
    setState(() {
      _index = index;
      _restored = false;
      _pendingPage = toLastPage ? -1 : 0;
      _flatIndex = 0;
      _chapterText.clear();
      _chapterPages.clear();
      _chapterStart.clear();
      _flatPages = const [];
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _load();
  }

  void _next() {
    final tr = L.of(context)!;
    if (_index + 1 < _chapters.length) {
      _jumpTo(_index + 1);
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(tr.lastChapter)));
    }
  }

  void _prev() => _jumpTo(_index - 1);

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context)!;
    final t = _bg;
    final dark = t.bg.computeLuminance() < 0.4;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        statusBarBrightness: dark ? Brightness.dark : Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          children: [
            Positioned.fill(child: DecoratedBox(decoration: _bg.decoration)),
            Positioned.fill(child: _body(t)),
            if (_showControls) ...[_topBar(t), _bottomBar(t)],
            if (_caching) _cacheBanner(t),
          ],
        ),
      ),
    );
  }

  Widget _body(ReaderBg t) {
    final tr = L.of(context)!;
    if (_loading) {
      return Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2, color: t.accent),
        ),
      );
    }
    if (_noChapterList || _error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _noChapterList ? tr.noEpisodeList : _error!,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, height: 1.6, color: t.dim),
              ),
              const SizedBox(height: 18),
              TextButton(
                onPressed: _load,
                child: Text(tr.retry, style: TextStyle(color: t.accent)),
              ),
            ],
          ),
        ),
      );
    }

    final c = _content;
    if (c == null || c.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tr.chapterNoContent,
                style: TextStyle(fontSize: 14, color: t.dim),
              ),
              const SizedBox(height: 8),
              Text(
                tr.chapterRuleHint,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.6,
                  color: t.dim.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(
                    onPressed: _load,
                    child: Text(tr.retry, style: TextStyle(color: t.accent)),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: _next,
                    child: Text(
                      tr.nextChapter,
                      style: TextStyle(color: t.accent),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    if (_pagedMode) return _pagedBody(t);

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => setState(() => _showControls = !_showControls),
      child: SafeArea(
        child: SingleChildScrollView(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(22, 60, 22, 90),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                c.title.isEmpty ? _chapters[_index].name : c.title,
                style: TextStyle(
                  fontSize: _fontSize + 4,
                  height: 1.45,
                  fontWeight: FontWeight.w700,
                  color: t.text,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (_fromCache) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: t.dim.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        tr.offline,
                        style: TextStyle(fontSize: 9.5, color: t.dim),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Text(
                    tr.charCount(c.charCount),
                    style: TextStyle(fontSize: 11.5, color: t.dim),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${_index + 1} / ${_chapters.length}',
                    style: TextStyle(fontSize: 11.5, color: t.dim),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              for (final p in c.paragraphs)
                Padding(
                  padding: const EdgeInsets.only(bottom: 15),
                  child: Text(
                    '　　$p',
                    style: TextStyle(
                      fontSize: _fontSize,
                      height: _lineHeight,
                      color: t.text,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              _chapterFooter(t),
            ],
          ),
        ),
      ),
    );
  }

  TextStyle _pageStyle(ReaderBg t) => TextStyle(
    fontSize: _fontSize,
    height: _lineHeight,
    color: t.text,
    letterSpacing: 0.2,
  );

  /// 按屏幕高度把整章切成页。用 TextPainter 量一遍，取每页右下角对应的字符位置。
  List<String> _paginate(String text, TextStyle style, Size size) {
    final pages = <String>[];
    final painter = TextPainter(textDirection: TextDirection.ltr);
    var start = 0;
    const bottomPad = 96.0;

    while (start < text.length) {
      final rest = text.substring(start);
      painter.text = TextSpan(text: rest, style: style);
      painter.layout(maxWidth: size.width);
      final usable = size.height - bottomPad;
      if (painter.height <= usable) {
        pages.add(rest);
        break;
      }
      final pos = painter.getPositionForOffset(
        Offset(size.width - 1, usable - 1),
      );
      var take = pos.offset;
      if (take <= 0) take = 1;
      final slice = rest.substring(0, take);
      final lastBreak = slice.lastIndexOf('\n');
      if (lastBreak > 0) take = lastBreak + 1;
      pages.add(rest.substring(0, take));
      start += take;
    }
    if (pages.isEmpty) pages.add(text);
    return pages;
  }

  Widget _pagedBody(ReaderBg t) {
    final c = _content;
    if (c == null || c.isEmpty) return const SizedBox.shrink();
    final style = _pageStyle(t);

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          if (_pagedSize != size ||
              _pagedFont != _fontSize ||
              _pagedLine != _lineHeight) {
            _pagedSize = size;
            _pagedFont = _fontSize;
            _pagedLine = _lineHeight;
            _chapterPages.clear();
          }
          _composePages(size);

          return Column(
            children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTapUp: _onPagedTap,
                  child: ClipRect(
                    child: PageView.builder(
                      controller: _pageCtrl,
                      itemCount: _flatPages.length,
                      onPageChanged: _onCurlLanded,
                      itemBuilder: (_, i) => _CoverPage(
                        controller: _pageCtrl,
                        index: i,
                        color: t.bg,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
                          child: Text(_flatPages[i].text, style: style),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 14),
                child: Row(
                  children: [
                    Text(
                      c.title.isEmpty ? _chapters[_index].name : c.title,
                      style: TextStyle(fontSize: 10.5, color: t.dim),
                    ),
                    const Spacer(),
                    Text(
                      '${_localPageOf(_flatIndex) + 1} / '
                      '${_chapterPages[_index]?.length ?? 1}',
                      style: TextStyle(fontSize: 10.5, color: t.dim),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// 点屏幕：左三分之一回翻，右三分之一前进，中间呼出菜单
  void _onPagedTap(TapUpDetails d) {
    final width = _pagedSize?.width ?? MediaQuery.sizeOf(context).width;
    final x = d.localPosition.dx;
    if (x < width * 0.30) {
      _pageBack();
    } else if (x > width * 0.70) {
      _pageForward();
    } else {
      setState(() => _showControls = !_showControls);
    }
  }

  void _pageForward() {
    if (_flatIndex + 1 < _flatPages.length) {
      _turnPage(1);
      return;
    }
    if (_index + 1 < _chapters.length) _jumpTo(_index + 1);
  }

  void _pageBack() {
    if (_flatIndex > 0) {
      _turnPage(-1);
      return;
    }
    if (_index > 0) _jumpTo(_index - 1, toLastPage: true);
  }

  /// 程序化翻页：走和手势同一套 PageView 动画，不会瞬移
  void _turnPage(int delta) {
    final target = _flatIndex + delta;
    if (target < 0 || target >= _flatPages.length) return;
    if (!_pageCtrl.hasClients) {
      _goToFlat(target);
      return;
    }
    _pageCtrl.animateToPage(
      target,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _goToFlat(int page) {
    _flatIndex = page;
    if (_pageCtrl.hasClients) {
      _pageCtrl.jumpToPage(page);
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_pageCtrl.hasClients) return;
      _pageCtrl.jumpToPage(page);
    });
  }

  int _localPageOf(int flatPage) {
    final start = _chapterStart[_index] ?? 0;
    final pages = _chapterPages[_index]?.length ?? 1;
    return (flatPage - start).clamp(0, pages - 1);
  }

  static String _textOf(ChapterContent c) =>
      c.paragraphs.map((p) => '　　$p').join('\n\n');

  /// 把一章正文记进页流，旧的分页结果作废
  void _rememberText(int chapter, ChapterContent c) {
    _chapterText[chapter] = _textOf(c);
    _chapterPages.remove(chapter);
  }

  /// 把备好正文的章节切成页、按章节升序拼成一条页流。
  /// 只在末尾追加，前面已经有页的下标不会被挪动，翻页时不会跳。
  void _composePages(Size size) {
    final style = _pageStyle(_bg);
    var added = false;
    for (final e in _chapterText.entries) {
      if (_chapterPages.containsKey(e.key)) continue;
      _chapterPages[e.key] = _paginate(e.value, style, size);
      added = true;
    }
    if (!added && _flatPages.isNotEmpty) return;

    final chapters = _chapterPages.keys.toList()..sort();
    final flat = <_ReaderPageText>[];
    _chapterStart.clear();
    for (final chapter in chapters) {
      _chapterStart[chapter] = flat.length;
      for (final text in _chapterPages[chapter]!) {
        flat.add(_ReaderPageText(chapter, text));
      }
    }
    _flatPages = flat;
  }

  /// 换章后把页流往前备两章，读到章末才有纸可翻
  void _ensureAhead() {
    if (!_pagedMode) return;
    final last = _flatPages.isEmpty ? _index : _flatPages.last.chapter;
    for (var c = last + 1; c <= _index + 2 && c < _chapters.length; c++) {
      unawaited(_appendChapter(c));
    }
  }

  Future<void> _appendChapter(int chapter) async {
    if (_chapterText.containsKey(chapter)) return;
    final epoch = _epoch;
    final cached = await NovelCache.read(
      widget.source.id,
      widget.book.pageUrl,
      chapter,
    );
    if (cached == null || !mounted || epoch != _epoch) return;
    if (_chapterText.containsKey(chapter)) return;
    setState(() => _rememberText(chapter, cached));
    _ensureAhead();
  }

  /// 页流翻到别的章了：记下位置，再把这一章的正文和标题补齐
  void _onCurlLanded(int flatPage) {
    if (flatPage < 0 || flatPage >= _flatPages.length) return;
    final landed = _flatPages[flatPage];
    final movedChapter = landed.chapter != _index;
    setState(() {
      _flatIndex = flatPage;
      _index = landed.chapter;
    });
    // 翻一页不用每页都落盘，换章立刻记，同章内按 4 秒节流
    final now = DateTime.now();
    if (movedChapter ||
        now.difference(_lastSaved) >= const Duration(seconds: 4)) {
      _lastSaved = now;
      _saveProgress();
    }
    _ensureAhead();
    if (movedChapter) unawaited(_syncChapter(landed.chapter));
  }

  Future<void> _syncChapter(int chapter) async {
    final epoch = _epoch;
    final cached = await NovelCache.read(
      widget.source.id,
      widget.book.pageUrl,
      chapter,
    );
    if (cached == null || !mounted || chapter != _index || epoch != _epoch) {
      return;
    }
    setState(() {
      _content = cached;
      _fromCache = true;
    });
  }

  /// 分页模式刚拿到正文：把位置钉到这一章的开头（或末尾），
  /// 页流总是从当前章开始排，所以下标 0 就是本章第一页。
  void _armPaged(ChapterContent c) {
    _rememberText(_index, c);
    final target = _pendingPage ?? 0;
    _pendingPage = null;
    final size = _pagedSize;
    if (target < 0 && size != null) {
      _composePages(size);
      final pages = _chapterPages[_index] ?? const <String>[];
      final local = pages.isEmpty ? 0 : pages.length - 1;
      _goToFlat((_chapterStart[_index] ?? 0) + local);
      return;
    }
    _goToFlat(_chapterStart[_index] ?? 0);
  }

  Widget _chapterFooter(ReaderBg t) {
    final tr = L.of(context)!;
    final hasNext = _index + 1 < _chapters.length;
    final hasPrev = _index > 0;
    return Column(
      children: [
        Divider(color: t.dim.withValues(alpha: 0.18), height: 40),
        Row(
          children: [
            if (hasPrev)
              Expanded(
                child: TextButton(
                  onPressed: _prev,
                  child: Text(
                    tr.prevChapter,
                    style: TextStyle(fontSize: 13.5, color: t.accent),
                  ),
                ),
              )
            else
              const Spacer(),
            if (hasNext)
              Expanded(
                child: TextButton(
                  onPressed: _next,
                  child: Text(
                    tr.nextChapter,
                    style: TextStyle(fontSize: 13.5, color: t.accent),
                  ),
                ),
              )
            else
              Expanded(
                child: Text(
                  tr.bookEnd,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: t.dim),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _topBar(ReaderBg t) {
    final tr = L.of(context)!;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  t.bg,
                  t.bg.withValues(alpha: 0.92),
                  t.bg.withValues(alpha: 0.0),
                ],
                stops: const [0, 0.62, 1],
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
                      icon: Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 18,
                        color: t.text,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        widget.book.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: t.text,
                        ),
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

  Widget _bottomBar(ReaderBg t) {
    final tr = L.of(context)!;
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [
                  t.bg,
                  t.bg.withValues(alpha: 0.92),
                  t.bg.withValues(alpha: 0.0),
                ],
                stops: const [0, 0.62, 1],
              ),
            ),
            child: SafeArea(
              top: false,
              minimum: const EdgeInsets.only(bottom: 14),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 18, 8, 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _barButton(
                      t,
                      Icons.skip_previous_rounded,
                      tr.prevChapter,
                      _index > 0 ? _prev : null,
                    ),
                    _barButton(t, Icons.list_rounded, tr.catalog, _showCatalog),
                    _barButton(
                      t,
                      Icons.skip_next_rounded,
                      tr.nextChapter,
                      _index + 1 < _chapters.length ? _next : null,
                    ),
                    _barButton(
                      t,
                      Icons.text_fields_rounded,
                      tr.typography,
                      _showSettings,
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

  Widget _barButton(
    ReaderBg t,
    IconData icon,
    String label,
    VoidCallback? onTap,
  ) {
    final enabled = onTap != null;
    final color = enabled ? t.text : t.dim.withValues(alpha: 0.4);
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 21, color: color),
            const SizedBox(height: 4),
            Text(label, style: TextStyle(fontSize: 10.5, color: color)),
          ],
        ),
      ),
    );
  }

  Widget _actionButton(ReaderBg t, String label, VoidCallback? onTap) {
    final tr = L.of(context)!;
    final enabled = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: t.dim.withValues(alpha: enabled ? 0.14 : 0.06),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            color: enabled ? t.text : t.dim.withValues(alpha: 0.55),
          ),
        ),
      ),
    );
  }

  Widget _cacheBanner(ReaderBg t) {
    final tr = L.of(context)!;
    final total = _chapters.isEmpty ? 1 : _chapters.length;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Container(
        color: t.bg.withValues(alpha: 0.97),
        padding: EdgeInsets.fromLTRB(
          22,
          MediaQuery.paddingOf(context).top + 12,
          22,
          12,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(
                  tr.cachingProgress(_cacheDone, _chapters.length),
                  style: TextStyle(fontSize: 11.5, color: t.dim),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => setState(() => _caching = false),
                  child: Text(
                    tr.stop,
                    style: TextStyle(fontSize: 11.5, color: t.accent),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: (_cacheDone / total).clamp(0.0, 1.0),
                minHeight: 3,
                backgroundColor: t.dim.withValues(alpha: 0.2),
                valueColor: AlwaysStoppedAnimation(t.accent),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showCatalog() {
    final tr = L.of(context)!;
    final t = _bg;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.3),
      builder: (sheetContext) => GlassSheet(
        child: _CatalogSheet(
          chapters: _chapters,
          currentIndex: _index,
          theme: t,
          onPick: (i) {
            Navigator.pop(sheetContext);
            _jumpTo(i);
          },
        ),
      ),
    );
  }

  void _showSettings() {
    final tr = L.of(context)!;
    final t = _bg;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.18),
      builder: (sheetContext) => GlassSheet(
        child: StatefulBuilder(
          builder: (context, setSheet) {
            final total = _chapters.length;
            final done = _cachedCount >= total && total > 0;
            return SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Text(
                          tr.fontSize,
                          style: TextStyle(fontSize: 13, color: t.dim),
                        ),
                        const Spacer(),
                        _stepButton(t, 'A-', () {
                          setSheet(() {});
                          setState(
                            () => _fontSize = (_fontSize - 1).clamp(14, 28),
                          );
                          _saveReader();
                        }),
                        SizedBox(
                          width: 46,
                          child: Text(
                            _fontSize.toStringAsFixed(0),
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 14, color: t.text),
                          ),
                        ),
                        _stepButton(t, 'A+', () {
                          setSheet(() {});
                          setState(
                            () => _fontSize = (_fontSize + 1).clamp(14, 28),
                          );
                          _saveReader();
                        }),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        Text(
                          L.of(context)!.lineHeight,
                          style: TextStyle(fontSize: 13, color: t.dim),
                        ),
                        const Spacer(),
                        _stepButton(t, '−', () {
                          setSheet(() {});
                          setState(
                            () => _lineHeight = (_lineHeight - 0.05).clamp(
                              1.30,
                              2.60,
                            ),
                          );
                          _saveReader();
                        }),
                        SizedBox(
                          width: 46,
                          child: Text(
                            _lineHeight.toStringAsFixed(2),
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 14, color: t.text),
                          ),
                        ),
                        _stepButton(t, '+', () {
                          setSheet(() {});
                          setState(
                            () => _lineHeight = (_lineHeight + 0.05).clamp(
                              1.30,
                              2.60,
                            ),
                          );
                          _saveReader();
                        }),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        Text(
                          tr.pageTurn,
                          style: TextStyle(fontSize: 13, color: t.dim),
                        ),
                        const Spacer(),
                        _actionButton(
                          t,
                          _pagedMode ? tr.pageLeftRight : tr.pageScroll,
                          () {
                            setState(() {
                              _pagedMode = !_pagedMode;
                              if (_pagedMode) _pendingPage = 0;
                            });
                            _saveReader();
                            if (_pagedMode && _content != null) {
                              _armPaged(_content!);
                              _ensureAhead();
                            }
                            Navigator.pop(sheetContext);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        Text(
                          tr.cache,
                          style: TextStyle(fontSize: 13, color: t.dim),
                        ),
                        const Spacer(),
                        Text(
                          done
                              ? tr.cachedAll(total)
                              : tr.cachedProgress(_cachedCount, total),
                          style: TextStyle(fontSize: 11.5, color: t.dim),
                        ),
                        const SizedBox(width: 10),
                        _actionButton(
                          t,
                          done ? tr.alreadyOffline : tr.cacheWholeBook,
                          done ? null : _cacheAll,
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        Text(
                          tr.bgColor,
                          style: TextStyle(fontSize: 13, color: t.dim),
                        ),
                        const Spacer(),
                        for (final b in kReaderBgs.take(4)) ...[
                          GestureDetector(
                            onTap: () {
                              setSheet(() {});
                              setState(() => _bg = b);
                              _saveReader();
                              Navigator.pop(sheetContext);
                            },
                            child: Container(
                              margin: const EdgeInsets.only(left: 12),
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: b.bg,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: b.id == _bg.id
                                      ? b.accent
                                      : t.dim.withValues(alpha: 0.35),
                                  width: b.id == _bg.id ? 2 : 1,
                                ),
                              ),
                            ),
                          ),
                        ],
                        GestureDetector(
                          onTap: () async {
                            Navigator.pop(sheetContext);
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const ReaderBackgroundPage(),
                              ),
                            );
                            if (!mounted) return;
                            final now = _store.readerPrefs;
                            setState(() {
                              _bg = readerBgById(now['bg'] as String?) ?? _bg;
                            });
                          },
                          child: Container(
                            margin: const EdgeInsets.only(left: 12),
                            width: 34,
                            height: 34,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: t.dim.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Icon(
                              Icons.more_horiz_rounded,
                              size: 18,
                              color: t.dim,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// 阅读偏好落盘：字号 / 行距 / 翻页 / 底色，下次开书直接还原
  void _saveReader() {
    _store.saveReaderPrefs({
      'font': _fontSize,
      'line': double.parse(_lineHeight.toStringAsFixed(2)),
      'paged': _pagedMode,
      'theme': kReaderBgs.indexOf(_bg),
      'bg': _bg.id,
    });
  }

  Widget _stepButton(ReaderBg t, String label, VoidCallback onTap) {
    final tr = L.of(context)!;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: t.dim.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(label, style: TextStyle(fontSize: 13, color: t.text)),
      ),
    );
  }
}

/// 目录面板：带搜索，长书里能直接定位
class _CatalogSheet extends StatefulWidget {
  const _CatalogSheet({
    required this.chapters,
    required this.currentIndex,
    required this.theme,
    required this.onPick,
  });

  final List<Episode> chapters;
  final int currentIndex;
  final ReaderBg theme;
  final ValueChanged<int> onPick;

  @override
  State<_CatalogSheet> createState() => _CatalogSheetState();
}

class _CatalogSheetState extends State<_CatalogSheet> {
  final _query = TextEditingController();
  late List<int> _hits = List.generate(widget.chapters.length, (i) => i);

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _search(String raw) {
    final k = raw.trim();
    setState(() {
      _hits = k.isEmpty
          ? List.generate(widget.chapters.length, (i) => i)
          : [
              for (var i = 0; i < widget.chapters.length; i++)
                if (widget.chapters[i].name.contains(k)) i,
            ];
    });
  }

  @override
  Widget build(BuildContext context) {
    final tr = L.of(context)!;
    final t = widget.theme;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.72,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
            child: Row(
              children: [
                Text(
                  tr.catalog,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: t.text,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  tr.chapterCount(widget.chapters.length),
                  style: TextStyle(fontSize: 12, color: t.dim),
                ),
                const Spacer(),
                Text(
                  tr.currentChapter(widget.currentIndex + 1),
                  style: TextStyle(fontSize: 12, color: t.dim),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: t.dim.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, size: 17, color: t.dim),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _query,
                      onChanged: _search,
                      style: TextStyle(fontSize: 13.5, color: t.text),
                      cursorColor: t.accent,
                      decoration: InputDecoration(
                        isDense: true,
                        filled: false,
                        border: InputBorder.none,
                        hintText: tr.searchChapter,
                        hintStyle: TextStyle(fontSize: 13.5, color: t.dim),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  if (_query.text.isNotEmpty)
                    GestureDetector(
                      onTap: () {
                        _query.clear();
                        _search('');
                      },
                      child: Icon(Icons.close_rounded, size: 16, color: t.dim),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: _hits.isEmpty
                ? Center(
                    child: Text(
                      tr.noMatchingChapter,
                      style: TextStyle(fontSize: 13, color: t.dim),
                    ),
                  )
                : ListView.builder(
                    controller: ScrollController(
                      initialScrollOffset:
                          (_hits.indexOf(widget.currentIndex) * 46.0 - 120)
                              .clamp(0, double.infinity),
                    ),
                    itemCount: _hits.length,
                    itemBuilder: (_, n) {
                      final i = _hits[n];
                      final active = i == widget.currentIndex;
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => widget.onPick(i),
                        child: Container(
                          height: 46,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          alignment: Alignment.centerLeft,
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  widget.chapters[i].name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    color: active ? t.accent : t.text,
                                    fontWeight: active
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                ),
                              ),
                              if (active)
                                Icon(
                                  Icons.play_arrow_rounded,
                                  size: 15,
                                  color: t.accent,
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SizedBox(height: MediaQuery.paddingOf(context).bottom),
        ],
      ),
    );
  }
}

/// 页流里的一页：记着它属于哪一章，跨章翻页时才知道自己走到哪了
class _ReaderPageText {
  const _ReaderPageText(this.chapter, this.text);

  final int chapter;
  final String text;
}

/// 覆盖式翻页：新页从右边压上来，翻过去的页钉在原地。
/// 和 PageView 共用同一套手势和惯性，只是把已经翻过的页抵住不跟着滑走。
class _CoverPage extends StatelessWidget {
  const _CoverPage({
    required this.controller,
    required this.index,
    required this.color,
    required this.child,
  });

  final PageController controller;
  final int index;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // PageController 本身不会在滚动时通知，得盯住底下的 ScrollPosition
    final listenable = controller.hasClients ? controller.position : controller;
    return AnimatedBuilder(
      animation: listenable,
      builder: (context, content) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final value = controller.hasClients
                ? (controller.page ?? controller.initialPage.toDouble())
                : controller.initialPage.toDouble();
            final delta = value - index;
            final shift = delta > 0 ? delta * width : 0.0;
            final over = delta < 0 ? (-delta).clamp(0.0, 1.0) : 0.0;

            return Transform.translate(
              offset: Offset(shift, 0),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: color, child: content!),
                  if (over > 0)
                    Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: 16,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                              colors: [
                                Colors.black.withValues(alpha: 0.13 * over),
                                Colors.black.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
      child: child,
    );
  }
}
