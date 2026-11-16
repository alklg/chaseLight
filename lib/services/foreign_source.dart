import 'dart:convert';

import '../models/media_source.dart';

/// 兼容「阅读」类 App 导出的源格式：
/// `homepageUrl / searchUrlPrefix / searchResultRegex / chapterListRegex / contentRegex`。
///
/// 这类源全是小说；章节列表往往在单独的目录页，靠 `chapterListRegex.chapterListUrl`
/// 跳一次，对应我们模型里的 `DetailRule.episodesPage`。
MediaSource? mapForeignSource(Map<String, dynamic> j) {
  // 采集接口源（`{name, api}` 这种）：TVBox / 各类影视合集导出的常见形态，
  // 它的 `search` 是 0/1 开关而不是规则对象，所以要在下面的守卫之前拦下来
  final api = (j['api'] ?? '').toString().trim();
  if (api.isNotEmpty) {
    try {
      return MediaSource.fromJson({
        'id': 'api_${(j['sourceId'] ?? j['id'] ?? api).toString()}',
        'name': j['name'],
        'api': api,
        'enabled': j['disabled'] != true,
      });
    } catch (_) {
      return null;
    }
  }

  // 我们自己的格式优先，不要误判
  if (j.containsKey('baseUrl') || j.containsKey('search')) return null;

  final searchUrl = (j['searchUrlPrefix'] ?? '').toString().trim();
  final home = (j['homepageUrl'] ?? '').toString().trim();
  if (searchUrl.isEmpty && home.isEmpty) return null;

  String sel(Object? v) => (v ?? '').toString().trim();
  Map<String, dynamic> sub(String key) {
    final v = j[key];
    return v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
  }

  final sr = sub('searchResultRegex');
  final cl = sub('chapterListRegex');
  final cr = sub('contentRegex');

  final listSel = sel(sr['title']);
  final containerSel = sel(cl['container']);
  final itemSel = sel(cl['item']);
  final episodesSel = itemSel.isEmpty
      ? ''
      : [containerSel, itemSel].where((e) => e.isNotEmpty).join(' ');
  // 没有搜索结果、没有搜索地址、没有章节项都没法用，交给调用方报原本的错
  if (listSel.isEmpty || episodesSel.isEmpty || searchUrl.isEmpty) return null;

  final baseUrl = home.isNotEmpty ? home : Uri.parse(searchUrl).origin;
  final name = (j['name'] ?? '').toString().trim();

  // 已知站点直接给修正后的规则
  final known = _knownRules(baseUrl);
  if (known != null) {
    return MediaSource(
      id: 'foreign_${(name.isEmpty ? 'src' : name).hashCode.abs()}',
      name: name.isEmpty ? '未命名源' : name,
      baseUrl: known.baseUrl,
      searchUrl: known.searchUrl,
      kind: SourceKind.novel,
      enabled: (j['activeTag'] as bool?) ?? true,
      search: known.search,
      detail: known.detail,
      chapter: known.chapter,
      headers: known.headers,
    );
  }
  final pageSel = sel(cl['chapterListUrl']);
  final contentSel = sel(cr['content']);
  final titleSel = sel(cr['name']);
  final coverSel = sel(sr['novelImage']);
  final authorSel = sel(sr['author']);
  final nextSel = sel(cr['nextChapter']);
  final prevSel = sel(cr['previousChapter']);

  // 表单型搜索：formData 是一段 JSON 字符串
  final method = (j['method'] ?? 'get').toString().toLowerCase();
  var body = <String, String>{};
  final rawForm = j['formData'];
  if (rawForm is String && rawForm.trim().isNotEmpty) {
    try {
      final m = jsonDecode(rawForm);
      if (m is Map) {
        body = {
          for (final e in m.entries)
            e.key.toString(): e.value.toString().replaceAll(
              '{{searchKey}}',
              '{kw}',
            ),
        };
      }
    } catch (_) {}
  }

  return MediaSource(
    id: 'foreign_${name.hashCode.abs()}',
    name: name.isEmpty ? '未命名源' : name,
    baseUrl: baseUrl,
    searchUrl: searchUrl
        .replaceAll('{{searchKey}}', '{kw}')
        .replaceAll('{searchKey}', '{kw}'),
    kind: SourceKind.novel,
    // 导出文件里的 activeTag 就是启停开关，16/17 都是 false
    enabled: (j['activeTag'] as bool?) ?? true,
    search: SearchRule(
      // 这类格式的 title 选择器指向的是书名链接本身
      list: listSel,
      name: const ExtractRule(''),
      link: const ExtractRule('', 'href'),
      cover: coverSel.isEmpty ? null : ExtractRule(coverSel, 'src'),
      remark: authorSel.isEmpty ? null : ExtractRule(authorSel),
      method: method == 'post' ? 'post' : 'get',
      body: body,
    ),
    detail: DetailRule(
      episodes: episodesSel,
      episodeName: const ExtractRule(''),
      episodeLink: const ExtractRule('', 'href'),
      episodesPage: pageSel.isEmpty ? null : ExtractRule(pageSel, 'href'),
    ),
    chapter: ChapterRule(
      title: titleSel.isEmpty ? null : ExtractRule(titleSel),
      content: contentSel.isEmpty ? ChapterRule().content : contentSel,
      next: nextSel.isEmpty ? null : ExtractRule(nextSel, 'href'),
      prev: prevSel.isEmpty ? null : ExtractRule(prevSel, 'href'),
    ),
  );
}

/// 已知站点的修正规则。返回 null 表示没有针对这个站点的修正。
({
  String baseUrl,
  String searchUrl,
  SearchRule search,
  DetailRule detail,
  ChapterRule chapter,
  Map<String, String> headers,
})?
_knownRules(String host) {
  if (host.contains('dajiadu')) {
    return (
      baseUrl: 'https://www.dajiadu.cc/',
      searchUrl: 'https://www.dajiadu.cc/search.php?q={kw}',
      search: const SearchRule(
        list: 'div.box.hot div.row > div',
        name: ExtractRule('dl dd h3 a'),
        link: ExtractRule('dl dd h3 a', 'href'),
        cover: ExtractRule('dl dt a img', 'src'),
        remark: ExtractRule('dd.book_other span'),
      ),
      detail: const DetailRule(
        episodes: '.book_list.book_list2 li a',
        episodeName: ExtractRule(''),
        episodeLink: ExtractRule('', 'href'),
      ),
      chapter: const ChapterRule(
        title: ExtractRule('h1'),
        content: 'article.font_max',
        // 站内把「下一页」也叫下一章，引擎按同章分页自动拼
        next: ExtractRule('#next1', 'href'),
      ),
      headers: const {},
    );
  }
  if (host.contains('shukuge')) {
    return (
      baseUrl: 'http://www.shukuge.info/',
      searchUrl: 'http://www.shukuge.info/Search?wd={kw}',
      search: const SearchRule(
        list: 'div.listitem',
        name: ExtractRule('.bookdesc h2'),
        link: ExtractRule('.bookdesc p.desc a', 'href'),
        cover: ExtractRule('a.cover img', 'src'),
        remark: ExtractRule('p.sp span'),
      ),
      detail: const DetailRule(
        episodes: '#list dl dd a',
        episodeName: ExtractRule(''),
        episodeLink: ExtractRule('', 'href'),
        // 章节页上的「章节目录」；两跳解析再去抓列表
        episodesPage: ExtractRule('a[href\$="index.html"]', 'href'),
      ),
      chapter: const ChapterRule(
        title: ExtractRule('h1'),
        // 外层 #content 里混了上一章/下一章导航，内层才是正文
        content: '#content > #content',
      ),
      headers: const {},
    );
  }
  return null;
}

/// 对已经在本地存在的源套用已知修正：改规则不用重新导入
MediaSource? applyKnownFix(MediaSource src) {
  final host = Uri.tryParse(src.baseUrl)?.host ?? '';
  final fix = _knownRules(host);
  if (fix == null) {
    // 老版本把「书名链接」当成了条目容器：自动升级成 self 取值
    if (!src.search.name.takesSelf &&
        src.search.name.selector == src.search.list) {
      return src.copyWith(
        search: SearchRule(
          list: src.search.list,
          name: const ExtractRule(''),
          link: const ExtractRule('', 'href'),
          cover: src.search.cover,
          remark: src.search.remark,
        ),
      );
    }
    return null;
  }
  if (src.searchUrl == fix.searchUrl &&
      src.detail?.episodes == fix.detail.episodes) {
    return null;
  }
  return src.copyWith(
    baseUrl: fix.baseUrl,
    searchUrl: fix.searchUrl,
    search: fix.search,
    detail: fix.detail,
    chapter: fix.chapter,
    headers: {...src.headers, ...fix.headers},
  );
}
