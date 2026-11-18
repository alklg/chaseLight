import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;

import 'package:fast_gbk/fast_gbk.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../models/drama.dart';
import '../models/media_source.dart';
import '../models/source_error.dart';

const kDefaultUserAgent =
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 '
    '(KHTML, like Gecko) Version/17.4 Safari/605.1.15';

typedef _Fetched = ({dom.Document doc, String body, Uri url});

/// 把一份源配置跑起来：抓页面 → 按 CSS 选择器提取 → 产出结构化数据。
class SourceRuleEngine {
  SourceRuleEngine({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// 个别站的证书链有问题，握手会被 Dart 直接拒掉，兜底用不校验证书的客户端
  late final http.Client _insecure = IOClient(
    io.HttpClient()..badCertificateCallback = (_, _, _) => true,
  );

  Map<String, String> _headers(MediaSource source) => {
    'User-Agent': kDefaultUserAgent,
    'Accept': 'text/html,application/xhtml+xml,*/*;q=0.8',
    'Accept-Language': 'zh-CN,zh;q=0.9,en;q=0.8',
    ...source.headers,
  };

  /// 慢站单独放宽：大家读首字节要 20s+
  Duration _timeoutFor(MediaSource source) {
    final host = Uri.tryParse(source.baseUrl)?.host ?? '';
    if (host.contains('dajiadu')) return const Duration(seconds: 20);
    if (host.contains('ixdzs')) return const Duration(seconds: 20);
    return const Duration(seconds: 8);
  }

  Future<http.Response> _get(
    Uri url,
    MediaSource source, {
    bool insecure = false,
    Duration? budget,
  }) {
    final client = insecure ? _insecure : _client;
    return client
        .get(url, headers: _headers(source))
        .timeout(budget ?? _timeoutFor(source));
  }

  Future<_Fetched> _load(Uri url, MediaSource source) async {
    late http.Response resp;
    try {
      resp = await _get(url, source);
    } on TimeoutException {
      throw SourceException('请求超时：${url.host}', code: SrcErr.timeout);
    } catch (e) {
      // 握手失败/连接被重置：先换不校验证书的客户端，再退到 http
      // 兜底重试只给 6 秒，别把失败拖成三倍时长
      try {
        resp = await _get(
          url,
          source,
          insecure: true,
          budget: const Duration(seconds: 6),
        );
      } catch (_) {
        if (url.scheme == 'https') {
          resp = await _get(
            url.replace(scheme: 'http'),
            source,
            insecure: true,
            budget: const Duration(seconds: 6),
          );
        } else {
          throw SourceException('网络错误：${_short(e)}', code: SrcErr.network);
        }
      }
    }
    if (resp.statusCode >= 400) {
      throw SourceException('HTTP ${resp.statusCode}（${url.host}）');
    }
    final body = _decodeBody(resp);
    return (doc: html_parser.parse(body), body: body, url: url);
  }

  String _decodeBody(http.Response resp) {
    final ct = resp.headers['content-type'] ?? '';
    final m = RegExp(
      r'''charset=["']?([\w-]+)''',
      caseSensitive: false,
    ).firstMatch(ct);
    final charset = (m?.group(1) ?? '').toLowerCase();
    final bytes = resp.bodyBytes;
    if (charset.contains('gb')) {
      try {
        return gbk.decode(bytes);
      } catch (_) {
        // 声明 GBK 实际是 UTF-8 的站不少，两种都试一遍
      }
    }
    try {
      return utf8.decode(bytes);
    } catch (_) {
      try {
        return gbk.decode(bytes);
      } catch (_) {
        return latin1.decode(bytes);
      }
    }
  }

  Future<List<SearchResult>> search(MediaSource source, String keyword) async {
    if (source.isApi) return _searchApi(source, keyword);
    final rawUrl = source.searchUrl.replaceAll(
      '{kw}',
      Uri.encodeQueryComponent(keyword),
    );
    final target = source.resolve(rawUrl);
    final fetched = source.search.method == 'post'
        ? await _loadPost(target, source)
        : await _load(target, source);
    final nodes = fetched.doc.querySelectorAll(source.search.list);
    final out = <SearchResult>[];
    final seen = <String>{};
    for (final node in nodes) {
      // 「阅读」格式的 title 选择器直接命中书名链接，条目本身就是 <a>：
      // 名字取自身文本，封面/作者到最近的祖先里找
      // 只有「条目就是链接」的源才需要往祖先找；容器型源就用条目本身
      final scope = source.search.name.takesSelf
          ? _scopeFor(node, source.search)
          : node;
      final title = source.search.name.takesSelf
          ? _clean(node.text)
          : _text(scope, source.search.name);
      if (title == null || title.isEmpty) continue;
      final linkRule = source.search.link ?? const ExtractRule('', 'href');
      final href = linkRule.takesSelf
          ? node.attributes['href']
          : _attr(scope, linkRule);
      if (href == null) continue;
      final url = source.resolve(href).toString();
      if (!seen.add(url)) continue;
      out.add(
        SearchResult(
          title: _clean(title),
          url: url,
          cover: _absUrl(source, _attr(scope, source.search.cover)),
          remark: _text(scope, source.search.remark),
          sourceId: source.id,
          sourceName: source.name,
          kind: source.kind,
        ),
      );
    }
    return out;
  }

  // ---------- 采集接口（苹果 CMS `api.php/provide/vod`） ----------

  /// 接口地址自带 query 时不能直接拼 `?`，统一走 Uri 合并
  Uri _apiUri(String api, Map<String, String> params) {
    final base = Uri.parse(api.trim());
    return base.replace(queryParameters: {...base.queryParameters, ...params});
  }

  Future<List<Map<String, dynamic>>> _apiList(
    Uri url,
    MediaSource source,
  ) async {
    late http.Response resp;
    try {
      resp = await _get(url, source);
    } on TimeoutException {
      throw SourceException('请求超时：${url.host}', code: SrcErr.timeout);
    } catch (e) {
      try {
        resp = await _get(url, source, insecure: true);
      } catch (_) {
        throw SourceException('网络错误：${_short(e)}', code: SrcErr.network);
      }
    }
    if (resp.statusCode >= 400) {
      throw SourceException('HTTP ${resp.statusCode}（${url.host}）');
    }
    final body = _decodeBody(resp).trim();
    dynamic decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      throw SourceException('接口返回的不是 JSON（${url.host}）');
    }
    final raw = decoded is Map
        ? decoded['list']
        : (decoded is List ? decoded : null);
    if (raw is! List) return const [];
    return [
      for (final e in raw)
        if (e is Map) Map<String, dynamic>.from(e),
    ];
  }

  Future<List<SearchResult>> _searchApi(
    MediaSource source,
    String keyword,
  ) async {
    final api = source.api!.trim();
    final list = await _apiList(
      _apiUri(api, {'ac': 'detail', 'wd': keyword}),
      source,
    );
    final out = <SearchResult>[];
    final seen = <String>{};
    for (final v in list) {
      final title = _clean((v['vod_name'] ?? '').toString());
      final id = (v['vod_id'] ?? '').toString().trim();
      if (title.isEmpty || id.isEmpty) continue;
      final url = _apiUri(api, {'ac': 'detail', 'ids': id}).toString();
      if (!seen.add(url)) continue;
      final remark = _clean((v['vod_remarks'] ?? '').toString());
      out.add(
        SearchResult(
          title: title,
          url: url,
          cover: _absUrl(source, (v['vod_pic'] ?? '').toString()),
          remark: remark.isEmpty
              ? _emptyToNull(_clean((v['vod_year'] ?? '').toString()))
              : remark,
          sourceId: source.id,
          sourceName: source.name,
          kind: source.kind,
        ),
      );
    }
    return out;
  }

  Future<DramaDetail> _detailApi(
    MediaSource source,
    String pageUrl, {
    String? fallbackTitle,
    String? fallbackCover,
  }) async {
    var uri = Uri.tryParse(pageUrl);
    if (uri == null || !uri.hasScheme) {
      uri = _apiUri(source.api!.trim(), {'ac': 'detail', 'ids': pageUrl});
    }
    final list = await _apiList(uri, source);
    final v = list.isEmpty ? null : list.first;
    final title = _clean((v?['vod_name'] ?? '').toString());
    return DramaDetail(
      title: title.isEmpty ? (fallbackTitle ?? source.name) : title,
      pageUrl: pageUrl,
      source: source,
      cover: _absUrl(source, (v?['vod_pic'] ?? '').toString()) ?? fallbackCover,
      desc: _plainText((v?['vod_content'] ?? '').toString()),
      episodes: v == null
          ? const []
          : _apiEpisodes(source, (v['vod_play_url'] ?? '').toString()),
    );
  }

  /// `vod_play_url` 形如 `第01集$url#第02集$url$$$另一条线路...`，
  /// 取 m3u8 直链最多的那条线路（没有就取第一条）。
  List<Episode> _apiEpisodes(MediaSource source, String raw) {
    final lines = raw.split(r'$$$').where((l) => l.trim().isNotEmpty).toList();
    if (lines.isEmpty) return const [];
    var best = lines.first;
    var bestScore = -1;
    for (final line in lines) {
      final score = RegExp(
        r'\.m3u8',
        caseSensitive: false,
      ).allMatches(line).length;
      if (score > bestScore) {
        bestScore = score;
        best = line;
      }
    }
    final out = <Episode>[];
    for (final part in best.split('#')) {
      final seg = part.trim();
      if (seg.isEmpty) continue;
      final at = seg.indexOf(r'$');
      if (at <= 0) continue;
      final name = _clean(seg.substring(0, at));
      final link = seg.substring(at + 1).trim();
      if (link.isEmpty) continue;
      out.add(
        Episode(
          name: name.isEmpty ? '第 ${out.length + 1} 集' : name,
          url: _abs(source, link) ?? link,
        ),
      );
    }
    return out;
  }

  /// 简介字段是 HTML 片段，取纯文本
  String? _plainText(String html) {
    if (html.trim().isEmpty) return null;
    final t = _clean(html_parser.parse(html).documentElement?.text ?? html);
    return _emptyToNull(t);
  }

  /// POST 表单搜索：字段里的 {kw} 已经替换好关键词
  Future<_Fetched> _loadPost(Uri url, MediaSource source) async {
    late http.Response resp;
    try {
      resp = await _client
          .post(
            url,
            headers: {
              ..._headers(source),
              'Content-Type': 'application/x-www-form-urlencoded',
            },
            body: source.search.body,
          )
          .timeout(_timeoutFor(source));
    } on TimeoutException {
      throw SourceException('请求超时：${url.host}', code: SrcErr.timeout);
    } catch (e) {
      try {
        resp = await _insecure
            .post(
              url,
              headers: {
                ..._headers(source),
                'Content-Type': 'application/x-www-form-urlencoded',
              },
              body: source.search.body,
            )
            .timeout(_timeoutFor(source));
      } catch (_) {
        throw SourceException('网络错误：${_short(e)}', code: SrcErr.network);
      }
    }
    if (resp.statusCode >= 400) {
      throw SourceException('HTTP ${resp.statusCode}（${url.host}）');
    }
    final body = _decodeBody(resp);
    return (doc: html_parser.parse(body), body: body, url: url);
  }

  /// 给「条目就是链接」的源找一个能查到封面/作者的祖先节点
  Element _scopeFor(Element node, SearchRule rule) {
    var scope = node;
    for (var i = 0; i < 4; i++) {
      final parent = scope.parent;
      if (parent is! Element) break;
      scope = parent;
      final cover = rule.cover;
      final remark = rule.remark;
      if (cover != null &&
          cover.selector.isNotEmpty &&
          scope.querySelector(cover.selector) != null) {
        return scope;
      }
      if (remark != null &&
          remark.selector.isNotEmpty &&
          scope.querySelector(remark.selector) != null) {
        return scope;
      }
    }
    return scope;
  }

  Future<List<SourceSearchResult>> searchAll(
    List<MediaSource> sources,
    String keyword, {
    void Function(SourceSearchResult)? onEach,
  }) async {
    final active = sources.where((s) => s.enabled).toList();
    if (active.isEmpty) return const [];
    return Future.wait(
      active.map((s) async {
        final sw = Stopwatch()..start();
        late final SourceSearchResult r;
        try {
          final items = await search(s, keyword);
          r = SourceSearchResult(source: s, items: items, elapsed: sw.elapsed);
        } catch (e) {
          r = SourceSearchResult(
            source: s,
            error: _friendly(e),
            elapsed: sw.elapsed,
          );
        }
        onEach?.call(r);
        return r;
      }),
    );
  }

  /// 浏览一页列表。返回这一页的条目和「下一页」地址（没有就是到底了）。
  Future<({List<SearchResult> items, String? next})> browse(
    MediaSource source,
    String pageUrl,
  ) async {
    final rule = source.browse;
    if (rule == null) {
      throw SourceException('这个源没有配置浏览规则', code: SrcErr.noBrowseRule);
    }

    final fetched = await _load(source.resolve(pageUrl), source);
    final items = <SearchResult>[];
    final seen = <String>{};

    for (final node in fetched.doc.querySelectorAll(rule.list)) {
      final title = _text(node, rule.name);
      if (title == null) continue;
      final linkRule = rule.link ?? const ExtractRule('', 'href');
      final href = _attr(node, linkRule);
      if (href == null) continue;
      final url = source.resolve(href).toString();
      if (!seen.add(url)) continue;
      items.add(
        SearchResult(
          title: _clean(title),
          url: url,
          cover: _absUrl(source, _attr(node, rule.cover)),
          remark: _text(node, rule.remark),
          sourceId: source.id,
          sourceName: source.name,
          kind: source.kind,
        ),
      );
    }

    String? next;
    if (rule.next != null) {
      final root = fetched.doc.documentElement;
      if (root != null) next = _abs(source, _attr(root, rule.next!));
    }

    return (items: items, next: next);
  }

  Future<DramaDetail> detail(
    MediaSource source,
    String pageUrl, {
    String? fallbackTitle,
    String? fallbackCover,
  }) async {
    if (source.isApi) {
      return _detailApi(
        source,
        pageUrl,
        fallbackTitle: fallbackTitle,
        fallbackCover: fallbackCover,
      );
    }
    final fetched = await _load(Uri.parse(pageUrl), source);
    final root = fetched.doc.documentElement;
    final rule = source.detail;

    String? title;
    String? cover;
    String? desc;
    final episodes = <Episode>[];

    if (rule != null && root != null) {
      if (rule.title != null) title = _text(root, rule.title!);
      if (rule.cover != null) cover = _attr(root, rule.cover!);
      if (rule.desc != null) desc = _text(root, rule.desc!);

      // 有些源把章节列表放在单独的目录页：先跟过去再解析
      var listDoc = fetched.doc;
      if (rule.episodesPage != null) {
        final path = _attr(root, rule.episodesPage!);
        if (path != null) {
          final page = await _load(source.resolve(path), source);
          listDoc = page.doc;
        }
      }

      final seen = <String>{};
      for (final node in listDoc.querySelectorAll(rule.episodes)) {
        final name = _text(node, rule.episodeName);
        final link = _attr(node, rule.episodeLink);
        if (name == null || link == null) continue;
        final url = source.resolve(link).toString();
        if (!seen.add('${_clean(name)}|$url')) continue;
        episodes.add(Episode(name: _clean(name), url: url));
      }
    }

    // 两列排版的书页会把奇偶回拆成两段，按名字里的序号重排回来
    if (episodes.length > 2) {
      final ordinals = episodes.map((e) => _ordinal(e.name)).toList();
      if (ordinals.every((o) => o > 0)) {
        final indexed = List.generate(
          episodes.length,
          (i) => (ord: ordinals[i], ep: episodes[i]),
        )..sort((a, b) => a.ord.compareTo(b.ord));
        episodes
          ..clear()
          ..addAll(indexed.map((e) => e.ep));
      }
    }

    return DramaDetail(
      title: (title == null || title.isEmpty)
          ? (fallbackTitle ?? source.name)
          : _clean(title),
      pageUrl: pageUrl,
      source: source,
      cover: _absUrl(source, cover) ?? fallbackCover,
      desc: desc == null ? null : _clean(desc),
      episodes: episodes,
    );
  }

  /// 抓一章正文。容器抓不到时返回空段落，由调用方决定怎么提示。
  Future<ChapterContent> chapter(
    MediaSource source,
    String chapterUrl, {
    String? fallbackTitle,
  }) async {
    final fetched = await _load(Uri.parse(chapterUrl), source);
    final rule = source.chapter ?? const ChapterRule();
    final root = fetched.doc.documentElement;

    String? title;
    String? next;
    String? prev;
    dom.Element? container;

    if (root != null) {
      if (rule.title != null) title = _text(root, rule.title!);
      if (rule.next != null) next = _attr(root, rule.next!);
      if (rule.prev != null) prev = _attr(root, rule.prev!);
      container = _contentOf(fetched.doc, rule);
    }

    final paragraphs = container == null
        ? <String>[]
        : extractParagraphs(container);

    // 一章被切成几页的站（如 550389.html → 550389_2.html）：
    // 「下一章」其实指向下一页，顺着抓完再拼起来
    var nextUrl = _abs(source, next);
    var cursor = nextUrl;
    var pages = 0;
    while (cursor != null &&
        pages < 6 &&
        _isSameChapterPage(chapterUrl, cursor)) {
      final more = await _load(Uri.parse(cursor), source);
      final c = _contentOf(more.doc, rule);
      if (c != null) paragraphs.addAll(extractParagraphs(c));
      final r = more.doc.documentElement;
      cursor = r != null && rule.next != null
          ? _abs(source, _attr(r, rule.next!))
          : null;
      pages++;
    }
    if (pages > 0) nextUrl = cursor;

    final clean = _tidyParagraphs(paragraphs, title ?? fallbackTitle);

    return ChapterContent(
      title: _clean(title ?? fallbackTitle ?? ''),
      url: chapterUrl,
      paragraphs: clean,
      nextUrl: nextUrl,
      prevUrl: _abs(source, prev),
      charCount: clean.fold<int>(0, (n, p) => n + p.length),
    );
  }

  /// 抓一话漫画的图片地址。和 chapter() 平行：那个取文字段落，这个取图片。
  /// 一话被切成多页时顺着 next 抓完（最多 6 页），把图片拼在一起。
  Future<ComicGallery> gallery(
    MediaSource source,
    String chapterUrl, {
    String? fallbackTitle,
  }) async {
    final fetched = await _load(Uri.parse(chapterUrl), source);
    final rule = source.chapter ?? const ChapterRule();
    final images = <String>[];
    final seen = <String>{};

    void collect(dom.Document doc) {
      dom.Element? container;
      for (final selector in rule.images.split(',')) {
        final sel = selector.trim();
        if (sel.isEmpty) continue;
        for (final el in doc.querySelectorAll(sel)) {
          if (el.querySelectorAll('img').isNotEmpty) {
            container = el;
            break;
          }
        }
        if (container != null) break;
      }
      if (container == null) return;
      for (final img in container.querySelectorAll('img')) {
        var raw = _imageUrl(img);
        final a = img.parent;
        if (raw == null && a != null && a.localName == 'a') raw = _imageUrl(a);
        if (raw == null) continue;
        final url = source.resolve(raw).toString();
        if (seen.add(url)) images.add(url);
      }
    }

    collect(fetched.doc);

    // 翻页链接是相对当前话的，不是相对 baseUrl（source.resolve 会把 /ch/ 丢掉）
    Uri? pageBase;
    try {
      pageBase = Uri.parse(chapterUrl);
    } catch (_) {}
    String? follow(String? raw) {
      if (raw == null || raw.trim().isEmpty) return null;
      try {
        final base = pageBase ?? Uri.parse(source.baseUrl);
        return base.resolve(raw.trim()).toString();
      } catch (_) {
        return null;
      }
    }

    String? nextUrl;
    final root = fetched.doc.documentElement;
    if (rule.next != null && root != null) {
      nextUrl = follow(_attr(root, rule.next!));
    }
    String? prevUrl;
    if (rule.prev != null && root != null) {
      prevUrl = follow(_attr(root, rule.prev!));
    }

    var cursor = nextUrl;
    var pages = 0;
    while (cursor != null &&
        pages < 6 &&
        _isSameChapterPage(chapterUrl, cursor)) {
      final more = await _load(Uri.parse(cursor), source);
      collect(more.doc);
      final r = more.doc.documentElement;
      cursor = r != null && rule.next != null
          ? follow(_attr(r, rule.next!))
          : null;
      pages++;
    }
    if (pages > 0) nextUrl = cursor;

    final title = root != null && rule.title != null
        ? _text(root, rule.title!)
        : null;
    return ComicGallery(
      title: _clean(title ?? fallbackTitle ?? ''),
      url: chapterUrl,
      images: images,
      nextUrl: nextUrl,
      prevUrl: prevUrl,
    );
  }

  /// 图片地址优先懒加载属性，最后才用 src。style 里的 url() 也兜一下。
  static String? _imageUrl(dom.Node node) {
    if (node is! dom.Element) return null;
    final attrs = {
      for (final e in node.attributes.entries)
        e.key.toString().toLowerCase(): e.value,
    };
    for (final key in const [
      'data-src',
      'data-original',
      'data-url',
      'data-echo',
      'data-lazy-src',
      'src',
      'file',
    ]) {
      final v = attrs[key]?.trim();
      if (v != null && _isImageUrl(v)) return v;
    }
    final srcset = attrs['srcset']?.trim();
    if (srcset != null && srcset.isNotEmpty) {
      final first = srcset.split(',').first.trim().split(RegExp(r'\s+')).first;
      if (_isImageUrl(first)) return first;
    }
    final m = RegExp(
      r'''url\(\s*["']?([^"')]+)''',
      caseSensitive: false,
    ).firstMatch(attrs['style'] ?? '');
    if (m != null && _isImageUrl(m.group(1)!)) return m.group(1)!.trim();
    return null;
  }

  static bool _isImageUrl(String raw) {
    final s = raw.trim();
    if (s.isEmpty || s.startsWith('data:')) return false;
    final lower = s.toLowerCase();
    return !lower.contains('blank') &&
        !lower.contains('placeholder') &&
        !lower.contains('loading');
  }

  dom.Element? _contentOf(dom.Document doc, ChapterRule rule) {
    for (final selector in rule.content.split(',')) {
      final sel = selector.trim();
      if (sel.isEmpty) continue;
      final el = doc.querySelector(sel);
      if (el != null && _meaningfulLength(el) >= 40) return el;
    }
    return null;
  }

  /// 判断 next 是「同一章的第 N 页」还是「下一章」
  bool _isSameChapterPage(String current, String next) {
    String stem(Uri u) {
      final seg = u.pathSegments.isEmpty ? '' : u.pathSegments.last;
      return seg.replaceAll(RegExp(r'(_\d+|p\d+)?\.html?$'), '');
    }

    try {
      final a = Uri.parse(current);
      final b = Uri.parse(next);
      if (a.host != b.host) return false;
      return stem(a) == stem(b);
    } catch (_) {
      return false;
    }
  }

  /// 去掉「(第 1/3 页)」这类分页标记，以及和章节名重复的首行
  List<String> _tidyParagraphs(List<String> input, String? title) {
    final out = <String>[];
    final t = (title ?? '').trim();
    for (final raw in input) {
      var s = raw.trim();
      if (s.isEmpty) continue;
      s = s
          .replaceAll(
            RegExp(r'\s*[\(（]\s*第\s*\d+\s*/\s*\d+\s*页\s*[\)）]\s*$'),
            '',
          )
          .trim();
      if (s.isEmpty) continue;
      // 「第(1/3)页」「(第 1/3 页)」都算分页标记
      final compact = s.replaceAll(RegExp(r'\s+'), '');
      if (RegExp(r'^第?[\(（]?\d+/\d+[\)）]?页?$').hasMatch(compact)) {
        continue;
      }
      // 站点的推广/水印行，短句才判，避免误删正文
      if (s.length < 60 &&
          const [
            '求收藏',
            '求推荐',
            '请记住本站',
            '一秒记住',
            '手机用户请',
            'wokwok',
            '最新章节',
          ].any(s.contains)) {
        continue;
      }
      if (t.isNotEmpty && s == t) continue;
      if (t.isNotEmpty && s.startsWith(t) && s.length <= t.length + 6) continue;
      out.add(s);
    }
    // 首段如果是「第 482 章 尾声（完）」这种章节标题，去掉
    if (out.length > 1 &&
        out.first.length <= 40 &&
        RegExp(r'^第\s*[0-9零一二三四五六七八九十百千]+\s*章').hasMatch(out.first)) {
      out.removeAt(0);
    }
    return out;
  }

  /// direct 模式下从播放页里抠出真正的视频地址
  Future<String?> directPlayUrl(MediaSource source, String playPageUrl) async {
    final rule = source.play.urlRule;
    final fetched = await _load(Uri.parse(playPageUrl), source);
    if (rule != null) {
      final root = fetched.doc.documentElement;
      if (root != null) {
        final v = _attr(root, rule) ?? _text(root, rule);
        if (v != null && _looksLikeVideo(v)) {
          return source.resolve(v).toString();
        }
      }
    }
    // 兜底：整页扫一遍 m3u8 / mp4
    final m = RegExp(
      r'''https?://[^\s"'<>\\]+?\.(?:m3u8|mp4)[^\s"'<>\\]*''',
    ).firstMatch(fetched.body);
    if (m != null) return m.group(0);
    final escaped = RegExp(
      r'''https?:\\/\\/[^\s"'<>]+?\.(?:m3u8|mp4)[^\s"'<>]*''',
    ).firstMatch(fetched.body);
    if (escaped != null) return escaped.group(0)!.replaceAll(r'\/', '/');
    return null;
  }

  static const _blockTags = {
    'p',
    'div',
    'br',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'li',
    'tr',
    'section',
    'article',
    'blockquote',
    'dd',
    'dt',
  };

  /// 把一段 HTML 按块级元素和 <br> 切成段落，避免整章挤成一坨。
  ///
  /// 容器里有成规模的 <p> 时优先只取 <p>：这类站点会把导航、版权模板
  /// 塞在同一容器里，按 <p> 取能把它们挡在外面。
  static List<String> extractParagraphs(dom.Element root) {
    final ps = root.querySelectorAll('p');
    if (ps.length >= 3) {
      final picked = <String>[];
      for (final p in ps) {
        final t = _clean(p.text);
        if (t.isNotEmpty) picked.add(t);
      }
      if (picked.length >= 3) return picked;
    }

    final out = <String>[];
    final buf = StringBuffer();

    void flush() {
      final t = _clean(buf.toString());
      if (t.isNotEmpty) out.add(t);
      buf.clear();
    }

    void walk(dom.Node node) {
      for (final child in node.nodes) {
        if (child is dom.Text) {
          buf.write(child.text);
        } else if (child is dom.Element) {
          final tag = child.localName;
          if (tag == 'script' || tag == 'style') continue;
          if (tag == 'br') {
            flush();
            continue;
          }
          final block = _blockTags.contains(tag);
          if (block) flush();
          walk(child);
          if (block) flush();
        }
      }
    }

    walk(root);
    flush();
    return out;
  }

  /// 只算真正会被读到的文字长度，把 <style>/<script> 排除掉
  int _meaningfulLength(dom.Element el) {
    var n = 0;
    void walk(dom.Node node) {
      for (final child in node.nodes) {
        if (child is dom.Text) {
          n += child.text.trim().length;
        } else if (child is dom.Element) {
          final tag = child.localName;
          if (tag == 'style' || tag == 'script') continue;
          walk(child);
        }
      }
    }

    walk(el);
    return n;
  }

  static const _cnDigits = {
    '零': 0,
    '一': 1,
    '二': 2,
    '两': 2,
    '三': 3,
    '四': 4,
    '五': 5,
    '六': 6,
    '七': 7,
    '八': 8,
    '九': 9,
  };
  static const _cnUnits = {'十': 10, '百': 100, '千': 1000};

  /// 从「第十二回」「第 12 章」这类标题里取出序号，取不到返回 -1
  static int _ordinal(String name) {
    final m = RegExp(
      r'第\s*([0-9零一二三四五六七八九十百千两]+)\s*[回章节話话集篇卷]',
    ).firstMatch(name);
    if (m == null) return -1;
    final raw = m.group(1)!;
    final direct = int.tryParse(raw);
    if (direct != null) return direct;

    var section = 0;
    var number = 0;
    for (final ch in raw.split('')) {
      if (_cnDigits.containsKey(ch)) {
        number = _cnDigits[ch]!;
      } else if (_cnUnits.containsKey(ch)) {
        final unit = _cnUnits[ch]!;
        section += (number == 0 ? 1 : number) * unit;
        number = 0;
      }
    }
    final value = section + number;
    return value == 0 ? -1 : value;
  }

  String? _abs(MediaSource source, String? raw) {
    if (raw == null || raw.isEmpty) return null;
    if (raw == '#') return null;
    try {
      return source.resolve(raw).toString();
    } catch (_) {
      return null;
    }
  }

  // ---------- 提取工具 ----------

  dom.Element? _node(dom.Element scope, ExtractRule rule) {
    if (rule.takesSelf) return scope;
    return scope.querySelector(rule.selector);
  }

  String? _text(dom.Element scope, ExtractRule? rule) {
    if (rule == null) return null;
    final el = _node(scope, rule);
    if (el == null) return null;
    final v = rule.isText ? el.text : (el.attributes[rule.attr] ?? el.text);
    return _emptyToNull(_clean(v));
  }

  String? _attr(dom.Element scope, ExtractRule? rule) {
    if (rule == null) return null;
    final el = _node(scope, rule);
    if (el == null) return null;
    if (rule.isText) return _emptyToNull(_clean(el.text));
    var v = el.attributes[rule.attr];
    // 常见的懒加载写法
    if (v == null && (rule.attr == 'src' || rule.attr == 'href')) {
      v =
          el.attributes['data-src'] ??
          el.attributes['data-original'] ??
          el.attributes['data-url'] ??
          el.attributes[rule.attr];
    }
    return _emptyToNull(v?.trim());
  }

  String? _absUrl(MediaSource source, String? raw) {
    if (raw == null || raw.isEmpty) return null;
    if (raw.startsWith('data:')) return null;
    try {
      return source.resolve(raw).toString();
    } catch (_) {
      return null;
    }
  }

  static String _clean(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();
  static String? _emptyToNull(String? s) => (s == null || s.isEmpty) ? null : s;

  static bool _looksLikeVideo(String s) =>
      s.contains('.m3u8') || s.contains('.mp4') || s.startsWith('http');

  static String _friendly(Object e) {
    if (e is SourceException) return e.message;
    return _short(e);
  }

  static String _short(Object e) {
    final s = e.toString();
    return s.length > 120 ? '${s.substring(0, 120)}…' : s;
  }

  void dispose() => _client.close();
}
