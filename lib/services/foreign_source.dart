import '../models/media_source.dart';

/// 兼容「阅读」类 App 导出的源格式：
/// `homepageUrl / searchUrlPrefix / searchResultRegex / chapterListRegex / contentRegex`。
///
/// 这类源全是小说；章节列表往往在单独的目录页，靠 `chapterListRegex.chapterListUrl`
/// 跳一次，对应我们模型里的 `DetailRule.episodesPage`。
MediaSource? mapForeignSource(Map<String, dynamic> j) {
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
  // 没有搜索结果或章节项就没法用，交给调用方报原本的错
  if (listSel.isEmpty || episodesSel.isEmpty) return null;

  final baseUrl = home.isNotEmpty ? home : Uri.parse(searchUrl).origin;

  // 已知改版站点的修正规则：老的导出文件里选择器已经对不上了
  final host = Uri.tryParse(baseUrl)?.host ?? '';
  if (host.contains('shukuge')) {
    return MediaSource(
      id: 'foreign_shukuge',
      name: (j['name'] ?? '').toString().trim().isEmpty
          ? '书趣阁'
          : (j['name'] ?? '').toString().trim(),
      baseUrl: 'http://www.shukuge.info/',
      searchUrl: 'http://www.shukuge.info/Search?wd={kw}',
      kind: SourceKind.novel,
      enabled: (j['activeTag'] as bool?) ?? true,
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
        content: '#content > #content',
      ),
    );
  }
  final name = (j['name'] ?? '').toString().trim();
  final pageSel = sel(cl['chapterListUrl']);
  final contentSel = sel(cr['content']);
  final titleSel = sel(cr['name']);
  final coverSel = sel(sr['novelImage']);
  final authorSel = sel(sr['author']);
  final nextSel = sel(cr['nextChapter']);
  final prevSel = sel(cr['previousChapter']);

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
      list: listSel,
      name: ExtractRule(listSel),
      link: ExtractRule(listSel, 'href'),
      cover: coverSel.isEmpty ? null : ExtractRule(coverSel, 'src'),
      remark: authorSel.isEmpty ? null : ExtractRule(authorSel),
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
