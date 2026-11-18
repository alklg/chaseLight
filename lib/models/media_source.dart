import 'source_error.dart';

/// 一条取值规则，字符串写法为 `css选择器@属性名`。
///
/// - `h1`             取 h1 的文本（属性省略时默认 text）
/// - `a.title@href`   取 a.title 的 href
/// - `img@data-src`   取 img 的 data-src
/// - `@href`          取条目自身（list 命中的那个元素）的 href
class ExtractRule {
  const ExtractRule(this.selector, [this.attr = 'text']);

  final String selector;
  final String attr;

  bool get takesSelf => selector.isEmpty;
  bool get isText => attr == 'text' || attr == 'textContent';

  static ExtractRule? tryParse(Object? raw) {
    if (raw is! String) return null;
    final s = raw.trim();
    if (s.isEmpty) return null;
    final at = s.lastIndexOf('@');
    if (at < 0) return ExtractRule(s);
    final selector = s.substring(0, at).trim();
    final attr = s.substring(at + 1).trim();
    return ExtractRule(selector, attr.isEmpty ? 'text' : attr);
  }

  String get raw => takesSelf ? '@$attr' : '$selector@$attr';
}

/// 搜索结果列表的解析规则。
class SearchRule {
  const SearchRule({
    required this.list,
    required this.name,
    this.link,
    this.cover,
    this.remark,
    this.method = 'get',
    this.body = const {},
  });

  /// 匹配每一条结果的 CSS 选择器
  final String list;
  final ExtractRule name;
  final ExtractRule? link;
  final ExtractRule? cover;
  final ExtractRule? remark;

  /// 搜索请求方式：get / post（表单站必须是 post）
  final String method;

  /// post 时的表单字段，值里可以用 {kw}
  final Map<String, String> body;

  factory SearchRule.fromJson(Map<String, dynamic> j) {
    final list = j['list'];
    if (list is! String || list.trim().isEmpty) {
      throw const SourceException(
        'search.list missing',
        code: SrcErr.missingSearchList,
      );
    }
    final name = ExtractRule.tryParse(j['name']);
    if (name == null) {
      throw const SourceException(
        'search.name missing',
        code: SrcErr.missingSearchName,
      );
    }
    return SearchRule(
      list: list.trim(),
      name: name,
      link: ExtractRule.tryParse(j['link']),
      cover: ExtractRule.tryParse(j['cover']),
      remark: ExtractRule.tryParse(j['remark']),
      method: (j['method'] as String?)?.toLowerCase() == 'post'
          ? 'post'
          : 'get',
      body: {
        if (j['body'] is Map)
          for (final e in (j['body'] as Map).entries)
            e.key.toString(): e.value.toString(),
      },
    );
  }

  Map<String, dynamic> toJson() => {
    'list': list,
    'name': name.raw,
    if (link != null) 'link': link!.raw,
    if (cover != null) 'cover': cover!.raw,
    if (remark != null) 'remark': remark!.raw,
    if (method != 'get') 'method': method,
    if (body.isNotEmpty) 'body': body,
  };
}

/// 详情页规则：标题、封面、简介，以及剧集 / 章节列表。
class DetailRule {
  const DetailRule({
    this.title,
    this.cover,
    this.desc,
    required this.episodes,
    required this.episodeName,
    required this.episodeLink,
    this.episodesPage,
  });

  final ExtractRule? title;
  final ExtractRule? cover;
  final ExtractRule? desc;

  /// 匹配每一个剧集 / 章节条目
  final String episodes;
  final ExtractRule episodeName;
  final ExtractRule episodeLink;

  /// 章节列表在另一个页面时，这里放那个链接的选择器（两跳源）
  final ExtractRule? episodesPage;

  factory DetailRule.fromJson(Map<String, dynamic> j) {
    final episodes = j['episodes'];
    if (episodes is! String || episodes.trim().isEmpty) {
      throw const SourceException(
        'detail.episodes missing',
        code: SrcErr.missingEpisodes,
      );
    }
    final name =
        ExtractRule.tryParse(j['episodeName']) ?? const ExtractRule('', 'text');
    final link =
        ExtractRule.tryParse(j['episodeLink']) ?? const ExtractRule('', 'href');
    return DetailRule(
      title: ExtractRule.tryParse(j['title']),
      cover: ExtractRule.tryParse(j['cover']),
      desc: ExtractRule.tryParse(j['desc']),
      episodes: episodes.trim(),
      episodeName: name,
      episodeLink: link,
      episodesPage: ExtractRule.tryParse(j['episodesPage']),
    );
  }

  Map<String, dynamic> toJson() => {
    if (title != null) 'title': title!.raw,
    if (cover != null) 'cover': cover!.raw,
    if (desc != null) 'desc': desc!.raw,
    'episodes': episodes,
    'episodeName': episodeName.raw,
    'episodeLink': episodeLink.raw,
    if (episodesPage != null) 'episodesPage': episodesPage!.raw,
  };
}

/// 这个源提供的是什么内容
enum SourceKind {
  /// 影视，走播放器
  video,

  /// 小说，走阅读器
  novel,

  /// 漫画，走看图器
  comic,
}

/// JSON 里的 kind 字符串 → 枚举。未知值一律当 video，和旧行为一致。
SourceKind kindFromJson(Object? raw) {
  final s = raw.toString().toLowerCase();
  if (s == 'novel') return SourceKind.novel;
  if (s == 'comic') return SourceKind.comic;
  return SourceKind.video;
}

/// 浏览分类：一个名字 + 一个入口地址，比如「经部」→ /jingbu/
class BrowseCategory {
  const BrowseCategory(this.name, this.url);

  final String name;
  final String url;
}

/// 浏览规则：不带关键词，直接看这个源有什么。
///
/// 翻页优先用页面上的「下一页」链接（`next`），没有的话退回 `{page}` 模板。
class BrowseRule {
  const BrowseRule({
    required this.categories,
    required this.list,
    required this.name,
    this.link,
    this.cover,
    this.remark,
    this.next,
    this.urlTemplate,
  });

  final List<BrowseCategory> categories;
  final String list;
  final ExtractRule name;
  final ExtractRule? link;
  final ExtractRule? cover;
  final ExtractRule? remark;

  /// 「下一页」链接的选择器，取不到就认为到底了
  final ExtractRule? next;

  /// 万一站点不给 next，用页码模板兜底，例如 /jingbu/index_{page}.html
  final String? urlTemplate;

  factory BrowseRule.fromJson(Map<String, dynamic> j) {
    final cats = <BrowseCategory>[];
    final raw = j['categories'];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map && item['name'] != null && item['url'] != null) {
          cats.add(
            BrowseCategory(item['name'].toString(), item['url'].toString()),
          );
        }
      }
    }
    final list = (j['list'] ?? '').toString().trim();
    if (list.isEmpty) {
      throw const SourceException(
        'browse.list missing',
        code: SrcErr.missingBrowseList,
      );
    }
    final name = ExtractRule.tryParse(j['name']);
    if (name == null) {
      throw const SourceException(
        'browse.name missing',
        code: SrcErr.missingBrowseName,
      );
    }
    return BrowseRule(
      categories: cats,
      list: list,
      name: name,
      link: ExtractRule.tryParse(j['link']),
      cover: ExtractRule.tryParse(j['cover']),
      remark: ExtractRule.tryParse(j['remark']),
      next: ExtractRule.tryParse(j['next']),
      urlTemplate: (j['urlTemplate'] ?? '').toString().trim().isEmpty
          ? null
          : j['urlTemplate'].toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
    'categories': [
      for (final c in categories) {'name': c.name, 'url': c.url},
    ],
    'list': list,
    'name': name.raw,
    if (link != null) 'link': link!.raw,
    if (cover != null) 'cover': cover!.raw,
    if (remark != null) 'remark': remark!.raw,
    if (next != null) 'next': next!.raw,
    if (urlTemplate != null) 'urlTemplate': urlTemplate,
  };
}

/// 小说正文 / 漫画图片的解析规则。找不到就按常见容器依次试。
class ChapterRule {
  const ChapterRule({
    this.title,
    this.content =
        '#content, #chaptercontent, .read-content, .content, #booktext',
    this.images = _defaultImages,
    this.next,
    this.prev,
  });

  static const _defaultImages =
      '#comic, #chapter, .comic-content, .chapter-content, .comic-page, '
      '.read-content, #content, .content';
  final ExtractRule? title;

  /// 小说正文容器选择器，可以用英文逗号写多个候选，按顺序试
  final String content;

  /// 漫画图片容器选择器，写法同 content。图片地址从容器里的 img 取，
  /// 依次试 data-src / data-original / src / style 里的 url()。
  final String images;

  /// 下一页 / 上一页（可选，用于连续阅读）
  final ExtractRule? next;
  final ExtractRule? prev;

  factory ChapterRule.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const ChapterRule();
    final c = (j['content'] ?? '').toString().trim();
    final imgs = (j['images'] ?? '').toString().trim();
    return ChapterRule(
      title: ExtractRule.tryParse(j['title']),
      content: c.isEmpty ? const ChapterRule().content : c,
      images: imgs.isEmpty ? const ChapterRule().images : imgs,
      next: ExtractRule.tryParse(j['next']),
      prev: ExtractRule.tryParse(j['prev']),
    );
  }

  Map<String, dynamic> toJson() => {
    if (title != null) 'title': title!.raw,
    'content': content,
    if (images != _defaultImages) 'images': images,
    if (next != null) 'next': next!.raw,
    if (prev != null) 'prev': prev!.raw,
  };
}

enum PlayMode {
  /// 播放页里是网页播放器，需要开 WebView 嗅探真实地址
  web,

  /// 播放页 HTML 里能直接抽到 m3u8/mp4 地址
  direct,
}

class PlayRule {
  const PlayRule({this.mode = PlayMode.web, this.urlRule});

  final PlayMode mode;

  /// mode = direct 时，用这条规则从播放页抽取视频直链
  final ExtractRule? urlRule;

  bool get isDirect => mode == PlayMode.direct && urlRule != null;

  factory PlayRule.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const PlayRule();
    final modeRaw = (j['type'] ?? 'web').toString().toLowerCase();
    final mode = modeRaw == 'direct' ? PlayMode.direct : PlayMode.web;
    return PlayRule(mode: mode, urlRule: ExtractRule.tryParse(j['url']));
  }

  Map<String, dynamic> toJson() => {
    'type': mode == PlayMode.direct ? 'direct' : 'web',
    if (urlRule != null) 'url': urlRule!.raw,
  };
}

/// 一个内容源。整份配置是纯 JSON，可以手动粘贴导入、也可以复制给别人。
class MediaSource {
  const MediaSource({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.searchUrl,
    required this.search,
    this.kind = SourceKind.video,
    this.detail,
    this.chapter,
    this.play = const PlayRule(),
    this.browse,
    this.headers = const {},
    this.enabled = true,
    this.api,
  });

  final String id;
  final String name;
  final String baseUrl;

  /// 搜索地址模板，`{kw}` 会被替换成关键词
  final String searchUrl;
  final SearchRule search;
  final SourceKind kind;
  final DetailRule? detail;

  /// 仅小说源使用
  final ChapterRule? chapter;

  /// 浏览规则（看这个源有什么），没配就只支持搜索
  final BrowseRule? browse;
  final PlayRule play;

  /// 采集接口地址（苹果 CMS `api.php/provide/vod` 这类）。
  /// 有它就整条走 JSON 接口，不再抓页面、也不再需要 search/play 规则。
  final String? api;

  /// 部分站点需要特定 UA / Referer
  final Map<String, String> headers;
  final bool enabled;

  bool get isNovel => kind == SourceKind.novel;
  bool get isComic => kind == SourceKind.comic;

  bool get isApi => api != null && api!.trim().isNotEmpty;

  MediaSource copyWith({
    String? name,
    String? baseUrl,
    String? searchUrl,
    SearchRule? search,
    SourceKind? kind,
    DetailRule? detail,
    ChapterRule? chapter,
    PlayRule? play,
    BrowseRule? browse,
    Map<String, String>? headers,
    bool? enabled,
    String? api,
  }) {
    return MediaSource(
      id: id,
      name: name ?? this.name,
      baseUrl: baseUrl ?? this.baseUrl,
      searchUrl: searchUrl ?? this.searchUrl,
      search: search ?? this.search,
      kind: kind ?? this.kind,
      detail: detail ?? this.detail,
      chapter: chapter ?? this.chapter,
      play: play ?? this.play,
      browse: browse ?? this.browse,
      headers: headers ?? this.headers,
      enabled: enabled ?? this.enabled,
      api: api ?? this.api,
    );
  }

  factory MediaSource.fromJson(Map<String, dynamic> j) {
    final name = j['name'];
    if (name is! String || name.trim().isEmpty) {
      throw const SourceException('missing name', code: SrcErr.missingName);
    }
    // 采集接口源：只有 name + api，其余规则由引擎按接口协议拼
    final api = (j['api'] ?? '').toString().trim();
    if (api.isNotEmpty) {
      final id = (j['id'] ?? '').toString().trim();
      return MediaSource(
        id: id.isEmpty ? name.trim() : id,
        name: name.trim(),
        baseUrl: _originOf(api),
        searchUrl: _apiUrl(api, 'detail', 'wd={kw}'),
        search: const SearchRule(list: 'api', name: ExtractRule('')),
        enabled: j['enabled'] is bool ? j['enabled'] as bool : true,
        headers: j['headers'] is Map
            ? (j['headers'] as Map).map(
                (k, v) => MapEntry(k.toString(), v.toString()),
              )
            : const {},
        kind: kindFromJson(j['kind']),
        api: api,
      );
    }
    final baseUrl = (j['baseUrl'] ?? '').toString().trim();
    if (baseUrl.isEmpty)
      throw const SourceException(
        'missing baseUrl',
        code: SrcErr.missingBaseUrl,
      );
    final searchRaw = j['search'];
    if (searchRaw is! Map)
      throw const SourceException('missing search', code: SrcErr.missingSearch);
    final searchUrl = (j['searchUrl'] ?? '').toString().trim();
    if (!searchUrl.contains('{kw}')) {
      throw const SourceException(
        'searchUrl needs {kw}',
        code: SrcErr.missingKw,
      );
    }
    final id = (j['id'] ?? '').toString().trim();
    return MediaSource(
      id: id.isEmpty ? name.trim() : id,
      name: name.trim(),
      baseUrl: baseUrl,
      searchUrl: searchUrl,
      search: SearchRule.fromJson(Map<String, dynamic>.from(searchRaw)),
      kind: kindFromJson(j['kind']),
      detail: j['detail'] is Map
          ? DetailRule.fromJson(Map<String, dynamic>.from(j['detail'] as Map))
          : null,
      chapter: j['chapter'] is Map
          ? ChapterRule.fromJson(Map<String, dynamic>.from(j['chapter'] as Map))
          : null,
      play: PlayRule.fromJson(
        j['play'] is Map ? Map<String, dynamic>.from(j['play'] as Map) : null,
      ),
      browse: j['browse'] is Map
          ? BrowseRule.fromJson(Map<String, dynamic>.from(j['browse'] as Map))
          : null,
      headers: j['headers'] is Map
          ? (j['headers'] as Map).map(
              (k, v) => MapEntry(k.toString(), v.toString()),
            )
          : const {},
      enabled: j['enabled'] is bool ? j['enabled'] as bool : true,
    );
  }

  Map<String, dynamic> toJson() {
    // 采集接口源只存接口地址，规则由引擎按 CMS 协议拼，不落假规则
    if (isApi) {
      return {
        'id': id,
        'name': name,
        'api': api!.trim(),
        'enabled': enabled,
        if (kind != SourceKind.video)
          'kind': kind == SourceKind.novel ? 'novel' : 'comic',
        if (headers.isNotEmpty) 'headers': headers,
      };
    }
    return {
      'id': id,
      'name': name,
      'baseUrl': baseUrl,
      'searchUrl': searchUrl,
      'search': search.toJson(),
      if (kind != SourceKind.video)
        'kind': kind == SourceKind.novel ? 'novel' : 'comic',
      if (detail != null) 'detail': detail!.toJson(),
      if (chapter != null) 'chapter': chapter!.toJson(),
      if (browse != null) 'browse': browse!.toJson(),
      if (kind == SourceKind.video) 'play': play.toJson(),
      if (headers.isNotEmpty) 'headers': headers,
      'enabled': enabled,
    };
  }

  /// 把可能相对的地址补成绝对地址。
  /// 注意统一走 Uri.resolve：手写 replace(path:) 会把 `?query` 当成路径转义掉。
  Uri resolve(String path) {
    final p = path.trim();
    if (p.isEmpty) return Uri.parse(baseUrl);
    if (p.startsWith('http://') || p.startsWith('https://')) {
      return Uri.parse(p);
    }
    if (p.startsWith('//')) return Uri.parse('https:$p');
    final base = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
    return Uri.parse(base).resolve(p);
  }
}

/// 采集接口的地址可能自带 query（`.../vod/at/json`），拼参数要判断用 ? 还是 &
String _apiUrl(String api, String ac, [String? extra]) {
  final sep = api.contains('?') ? '&' : '?';
  final tail = extra == null || extra.isEmpty ? '' : '&$extra';
  return '$api${sep}ac=$ac$tail';
}

/// 只取协议 + 域名，给「源列表」显示用
String _originOf(String url) {
  final u = Uri.tryParse(url);
  if (u == null || u.host.isEmpty) return url;
  return u.hasPort
      ? '${u.scheme}://${u.host}:${u.port}'
      : '${u.scheme}://${u.host}';
}
