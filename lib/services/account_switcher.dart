import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/user_account.dart';
import 'supabase_service.dart';

/// 切走时留下的一条账号记录。
///
/// token 只存系统安全存储（iOS Keychain / Android Keystore），不落明文。
/// 资料快照只用于切换列表展示，切回去后仍以云端 profiles 为准。
class SavedAccount {
  const SavedAccount({
    required this.uid,
    required this.email,
    required this.accessToken,
    required this.refreshToken,
    this.nickname,
    this.colorValue,
  });

  final String uid;
  final String email;
  final String accessToken;
  final String refreshToken;
  final String? nickname;
  final int? colorValue;

  String get displayName {
    final n = nickname?.trim() ?? '';
    if (n.isNotEmpty) return n;
    if (email.isNotEmpty) return email;
    return uid;
  }

  factory SavedAccount.fromJson(Map<String, dynamic> j) => SavedAccount(
    uid: (j['uid'] as String?) ?? '',
    email: (j['email'] as String?) ?? '',
    accessToken: (j['accessToken'] as String?) ?? '',
    refreshToken: (j['refreshToken'] as String?) ?? '',
    nickname: j['nickname'] as String?,
    colorValue: (j['colorValue'] as num?)?.toInt(),
  );

  Map<String, dynamic> toJson() => {
    'uid': uid,
    'email': email,
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    if (nickname != null) 'nickname': nickname,
    if (colorValue != null) 'colorValue': colorValue,
  };
}

/// 账号切换。
///
/// 与「退出登录」的区别只在切走前有没有调 [rememberCurrent]：
/// 记住了就能用 [switchTo] 直接回来；没记住就只能靠密码重新登录。
class AccountSwitcher {
  const AccountSwitcher._();

  static const _key = 'saved_accounts.v1';
  static const _sourcesSnapshotPrefix = 'sources_snapshot.';
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  static Future<List<SavedAccount>> load() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final e in decoded)
          if (e is Map) SavedAccount.fromJson(Map<String, dynamic>.from(e)),
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> _write(List<SavedAccount> accounts) async {
    await _storage.write(
      key: _key,
      value: jsonEncode(accounts.map((e) => e.toJson()).toList()),
    );
  }

  /// 记住当前账号。按 uid 覆盖，重复调用只会把 token 刷新成最新的。
  static Future<void> rememberCurrent(UserAccount? me) async {
    if (!SupabaseService.available) return;
    final session = SupabaseService.client.auth.currentSession;
    final refresh = session?.refreshToken;
    if (session == null || refresh == null || refresh.isEmpty) return;
    if (me == null || me.id.isEmpty) return;

    final saved = SavedAccount(
      uid: me.id,
      email: SupabaseService.email ?? '',
      accessToken: session.accessToken,
      refreshToken: refresh,
      nickname: me.nickname,
      colorValue: me.colorValue,
    );
    final all = await load();
    final i = all.indexWhere((e) => e.uid == saved.uid);
    if (i >= 0) {
      all[i] = saved;
    } else {
      all.add(saved);
    }
    await _write(all);
  }

  /// 存某账号的源快照（切走前抓，供别的账号一键迁移）
  static Future<void> saveSourcesSnapshot(
    String uid,
    List<String> sourceJson,
  ) async {
    if (uid.isEmpty) return;
    await _storage.write(
      key: '$_sourcesSnapshotPrefix$uid',
      value: jsonEncode(sourceJson),
    );
  }

  /// 读某账号的源快照；没有就返回空
  static Future<List<String>> loadSourcesSnapshot(String uid) async {
    try {
      final raw = await _storage.read(key: '$_sourcesSnapshotPrefix$uid');
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded.map((e) => e.toString()).toList();
    } catch (_) {
      return const [];
    }
  }

  /// 删账号时连源快照一起清
  static Future<void> forget(String uid) async {
    final all = await load();
    all.removeWhere((e) => e.uid == uid);
    await _write(all);
    await _storage.delete(key: '$_sourcesSnapshotPrefix$uid');
  }

  /// 恢复某个账号的会话。
  ///
  /// accessToken 没过期时 SDK 直接用它，省一次 /token 请求；
  /// 过期了会自己拿 refreshToken 换新的。
  static Future<bool> switchTo(SavedAccount account) async {
    if (!SupabaseService.available || account.refreshToken.isEmpty) {
      return false;
    }
    try {
      await SupabaseService.client.auth.setSession(
        account.refreshToken,
        accessToken: account.accessToken,
      );
      return SupabaseService.signedIn;
    } catch (_) {
      return false;
    }
  }
}
