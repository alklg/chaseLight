import 'package:flutter_test/flutter_test.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:light/models/media_source.dart';
import 'package:light/services/rule_engine.dart';

/// 无网络的离线解析验证：确认漫画图片规则能从懒加载属性里取出地址、跳过占位图、
/// 相对地址按 baseUrl 补全，并且一话拆多页时能顺着 next 串起来。
void main() {
  test('gallery 解析懒加载图片、跳过占位图、补全相对地址', () async {
    const page = '''
      <html><body>
        <h1 class="title">第1话</h1>
        <div id="comic-content">
          <img src="/blank.png" data-src="/images/1.jpg">
          <img src="/images/2.jpg">
          <img src="data:image/gif;base64,AAAA">
          <img data-original="https://cdn.example.com/3.webp">
        </div>
      </body></html>
    ''';

    final client = MockClient((req) async {
      return http.Response(
        page,
        200,
        headers: {'content-type': 'text/html; charset=utf-8'},
      );
    });
    final engine = SourceRuleEngine(client: client);
    addTearDown(engine.dispose);

    final source = MediaSource(
      id: 'test',
      name: 'test',
      baseUrl: 'https://example.com',
      searchUrl: 'https://example.com/s?q={kw}',
      search: const SearchRule(list: '.item', name: ExtractRule('.t')),
      kind: SourceKind.comic,
      chapter: const ChapterRule(
        images: '#comic-content',
        title: ExtractRule('.title', 'text'),
      ),
    );

    final g = await engine.gallery(source, 'https://example.com/ch/1.html');
    expect(g.title, '第1话');
    expect(g.images, [
      'https://example.com/images/1.jpg',
      'https://example.com/images/2.jpg',
      'https://cdn.example.com/3.webp',
    ]);
  });

  test('gallery 顺着 next 抓完同一话的多页', () async {
    final pages = {
      'https://example.com/ch/1.html': '''
        <div id="comic-content"><img data-src="/p1.jpg"></div>
        <a class="next" href="1_2.html">下一页</a>
      ''',
      'https://example.com/ch/1_2.html': '''
        <div id="comic-content"><img data-src="/p2.jpg"></div>
        <a class="next" href="2.html">下一话</a>
      ''',
      'https://example.com/ch/2.html': '''
        <div id="comic-content"><img data-src="/p3.jpg"></div>
      ''',
    };
    final client = MockClient((req) async {
      return http.Response(
        pages[req.url.toString()] ?? '',
        200,
        headers: {'content-type': 'text/html; charset=utf-8'},
      );
    });
    final engine = SourceRuleEngine(client: client);
    addTearDown(engine.dispose);

    final source = MediaSource(
      id: 'test',
      name: 'test',
      baseUrl: 'https://example.com',
      searchUrl: 'https://example.com/s?q={kw}',
      search: const SearchRule(list: '.item', name: ExtractRule('.t')),
      kind: SourceKind.comic,
      chapter: const ChapterRule(
        images: '#comic-content',
        next: ExtractRule('.next', 'href'),
      ),
    );

    final g = await engine.gallery(source, 'https://example.com/ch/1.html');
    expect(g.images, [
      'https://example.com/p1.jpg',
      'https://example.com/p2.jpg',
    ]);
    // 下一话不该被并进当前话
    expect(g.nextUrl, 'https://example.com/ch/2.html');
  });
}
