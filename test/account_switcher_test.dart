import 'dart:convert';

import 'package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:light/services/account_switcher.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Map<String, String> store;

  setUp(() {
    store = <String, String>{};
    FlutterSecureStoragePlatform.instance = TestFlutterSecureStoragePlatform(
      store,
    );
  });

  SavedAccount account(String uid) => SavedAccount(
        uid: uid,
        email: '$uid@example.com',
        accessToken: 'access-$uid',
        refreshToken: 'refresh-$uid',
        nickname: uid == 'a' ? '小满' : null,
        colorValue: 0xFF4C8DFF,
      );

  test('SavedAccount JSON 往返不丢字段', () {
    final original = account('a');
    final restored = SavedAccount.fromJson(
      jsonDecode(jsonEncode(original.toJson())) as Map<String, dynamic>,
    );
    expect(restored.uid, original.uid);
    expect(restored.email, original.email);
    expect(restored.accessToken, original.accessToken);
    expect(restored.refreshToken, original.refreshToken);
    expect(restored.nickname, original.nickname);
    expect(restored.colorValue, original.colorValue);
    expect(restored.displayName, '小满');
  });

  test('displayName 没昵称时退回邮箱', () {
    expect(account('b').displayName, 'b@example.com');
  });

  test('空存储读出空列表', () async {
    expect(await AccountSwitcher.load(), isEmpty);
  });

  test('load 能还原已保存的多个账号', () async {
    store['saved_accounts.v1'] = jsonEncode([
      account('a').toJson(),
      account('b').toJson(),
    ]);
    final list = await AccountSwitcher.load();
    expect(list.length, 2);
    expect(list.map((e) => e.uid), ['a', 'b']);
    expect(list.first.displayName, '小满');
    expect(list.last.refreshToken, 'refresh-b');
  });

  test('forget 只删指定账号，不影响其他账号', () async {
    store['saved_accounts.v1'] = jsonEncode([
      account('a').toJson(),
      account('b').toJson(),
    ]);
    await AccountSwitcher.forget('a');
    final list = await AccountSwitcher.load();
    expect(list.length, 1);
    expect(list.single.uid, 'b');
    expect(list.single.refreshToken, 'refresh-b');
  });

  test('存储里是坏数据时安全返回空列表', () async {
    store['saved_accounts.v1'] = 'not a json';
    expect(await AccountSwitcher.load(), isEmpty);
  });
}
