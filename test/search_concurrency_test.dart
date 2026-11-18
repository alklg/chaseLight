import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:light/models/media_source.dart';
import 'package:light/services/foreign_source.dart';
import 'package:light/services/rule_engine.dart';

void main() {
  test('concurrency', () async {
    const p =
        '/Users/guochen/Library/Containers/com.tencent.xinWeChat/Data/Documents/xwechat_files/wxid_61egpbgol8nb22_9a18/temp/drag/exportSource-1794639616519(1).json';
    final list = jsonDecode(File(p).readAsStringSync()) as List;
    final engine = SourceRuleEngine();
    final srcs = <MediaSource>[];
    for (final raw in list) {
      final m = Map<String, dynamic>.from(raw as Map);
      final s = mapForeignSource(m);
      if (s != null && ['shukuge', 'ixdzs', 'dajiadu'].any(s.baseUrl.contains)) {
        srcs.add(s);
      }
    }
    final sw = Stopwatch()..start();
    final results = await engine.searchAll(srcs, '同学');
    sw.stop();
    // ignore: avoid_print
    print('总耗时 ${sw.elapsedMilliseconds}ms，源 ${srcs.length} 个');
    for (final r in results) {
      // ignore: avoid_print
      print('  ${r.source.name}: ${r.items.length} 条，${r.elapsed.inMilliseconds}ms');
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}
