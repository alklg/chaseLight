import '../models/drama.dart';
import '../models/media_source.dart';
import 'supabase_service.dart';

/// 收藏与进度的云同步。
///
/// 设计原则：**静默失败**。没登录、没网、表没建，一律吞掉异常——
/// 本地数据永远是主数据，云端只是副本。同步坏了不能让 App 用不了。
/// 落库的 kind 字符串：小说 / 漫画 / 视频三份分开，别让漫画归到视频里
String _kindText(SourceKind kind) => switch (kind) {
  SourceKind.novel => 'novel',
  SourceKind.comic => 'comic',
  _ => 'video',
};

class SyncService {
  static bool get _ready =>
      SupabaseService.available && SupabaseService.signedIn;

  static String? get _uid => SupabaseService.user?.id;

  /// 同步请求必须绑定「发起时的账号」。
  ///
  /// async 方法在第一个 await 前是同步执行的，所以在方法开头读一次 uid 存成快照，
  /// 整个方法都用这个快照：即使中途切了账号、client token 变成别人，
  /// 写请求里的 user_id 仍是发起账号——RLS 会拒绝跨账号写入，绝不串号。
  /// （代价：极端竞态下这次写入被 RLS 丢弃，但本地数据还在，下次可重推。）

  /// 更新资料。只推传进来的字段，没传的不动。
  static Future<void> pushProfile({
    String? nickname,
    String? signature,
    int? gender,
    int? color,
    String? birthday,
    String? avatarUrl,
    String? coverUrl,
  }) async {
    if (!_ready) return;
    final uid = _uid;
    if (uid == null) return;
    try {
      await SupabaseService.client.from('profiles').upsert({
        'id': uid,
        if (nickname != null) 'nickname': nickname.trim(),
        if (signature != null) 'signature': signature.trim(),
        if (gender != null) 'gender': gender,
        if (color != null) 'color': color,
        if (birthday != null) 'birthday': birthday.isEmpty ? null : birthday,
        if (avatarUrl != null) 'avatar': avatarUrl,
        if (coverUrl != null) 'cover': coverUrl,
      });
    } catch (_) {}
  }

  // ---------------- 资料 ----------------

  /// 登录后调用：把云端资料拉回来（只取本地还没填的字段，见 store）。
  /// 单本时长：小说和视频分两张表，key 用 detail_url
  static String _timeTable(String kind) => switch (kind) {
    'novel' => 'novel_time',
    'comic' => 'comic_time',
    _ => 'video_time',
  };

  static Future<void> pushMediaTime({
    required String kind,
    required String sourceId,
    required String detailUrl,
    required String title,
    required int seconds,
  }) async {
    if (!_ready) return;
    final uid = _uid;
    if (uid == null) return;
    try {
      await SupabaseService.client.from(_timeTable(kind)).upsert({
        'user_id': uid,
        'detail_url': detailUrl,
        'source_id': sourceId,
        'title': title,
        'seconds': seconds,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'user_id,detail_url');
    } catch (_) {}
  }

  static Future<List<Map<String, dynamic>>> pullMediaTime(String kind) async {
    if (!_ready) return const [];
    final uid = _uid;
    if (uid == null) return const [];
    try {
      final rows = await SupabaseService.client
          .from(_timeTable(kind))
          .select('detail_url,source_id,title,seconds')
          .eq('user_id', uid);
      return (rows as List).cast<Map<String, dynamic>>();
    } catch (_) {
      return const [];
    }
  }

  /// 三类总时长，各存各的列，互不混算（换设备以较大值为准）
  static Future<void> pushStats({
    required int read,
    required int watch,
    required int comic,
  }) async {
    if (!_ready) return;
    final uid = _uid;
    if (uid == null) return;
    try {
      await SupabaseService.client
          .from('profiles')
          .update({
            'read_seconds': read,
            'watch_seconds': watch,
            'comic_seconds': comic,
          })
          .eq('id', uid);
    } catch (_) {}
  }

  /// 阅读器偏好（字号/行距/底色/翻页方式）。整份 JSON 覆盖，改动不频繁。
  static Future<void> pushReaderPrefs(Map<String, dynamic> prefs) async {
    if (!_ready) return;
    final uid = _uid;
    if (uid == null) return;
    try {
      await SupabaseService.client
          .from('profiles')
          .update({'reader_prefs': prefs})
          .eq('id', uid);
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> pullProfile() async {
    if (!_ready) return null;
    final uid = _uid;
    if (uid == null) return null;
    try {
      return await SupabaseService.client
          .from('profiles')
          .select()
          .eq('id', uid)
          .maybeSingle();
    } catch (_) {
      return null;
    }
  }

  // ---------------- 收藏 ----------------

  static Future<void> pushFavorite(FavoriteItem f) async {
    if (!_ready) return;
    final uid = _uid;
    if (uid == null) return;
    try {
      await SupabaseService.client.from('favorites').upsert({
        'user_id': uid,
        'source_id': f.sourceId,
        'source_name': f.sourceName,
        'title': f.title,
        'detail_url': f.detailUrl,
        'cover': f.cover,
        'kind': _kindText(f.kind),
        // 重新收藏同一条时复用原行，清掉软删除标记
        'deleted_at': null,
      }, onConflict: 'user_id,source_id,detail_url');
    } catch (_) {
      // 静默：表没建、没网、权限不足都走这里
    }
  }

  /// 软删除：只打标记不物理删，让其他设备能同步到"这条被删了"。
  /// v2 SQL 没跑时 deleted_at 列不存在，update 会抛错被吞——此时退化为物理删。
  static Future<void> removeFavorite(FavoriteItem f) async {
    if (!_ready) return;
    final uid = _uid;
    if (uid == null) return;
    try {
      await SupabaseService.client
          .from('favorites')
          .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
          .eq('user_id', uid)
          .eq('detail_url', f.detailUrl);
    } catch (_) {
      // 列不存在（v2 未跑）：退回物理删
      try {
        await SupabaseService.client
            .from('favorites')
            .delete()
            .eq('user_id', uid)
            .eq('detail_url', f.detailUrl);
      } catch (_) {}
    }
  }

  static Future<List<FavoriteItem>> pullFavorites() async {
    if (!_ready) return const [];
    final uid = _uid;
    if (uid == null) return const [];
    try {
      final rows = await SupabaseService.client
          .from('favorites')
          .select()
          .eq('user_id', uid)
          .order('created_at', ascending: false);
      return [
        for (final r in rows as List)
          // v2 未跑时没有 deleted_at 这个 key，视为未删除
          if (r['deleted_at'] == null)
            FavoriteItem(
              sourceId: r['source_id'] as String? ?? '',
              sourceName: r['source_name'] as String? ?? '',
              title: r['title'] as String? ?? '',
              detailUrl: r['detail_url'] as String? ?? '',
              cover: r['cover'] as String?,
              kind: kindFromJson(r['kind']),
              addedAt:
                  DateTime.tryParse(r['created_at'] as String? ?? '') ??
                  DateTime.now(),
            ),
      ];
    } catch (_) {
      return const [];
    }
  }

  // ---------------- 进度 ----------------

  static Future<void> pushProgress(WatchRecord r) async {
    if (!_ready) return;
    final uid = _uid;
    if (uid == null) return;
    try {
      await SupabaseService.client.from('progress').upsert({
        'deleted_at': null, // 重新观看时复用原行、清掉软删标记
        'user_id': uid,
        'source_id': r.sourceId,
        'detail_url': r.detailUrl,
        'title': r.title,
        'cover': r.cover,
        'kind': _kindText(r.kind),
        'total_episodes': r.totalEpisodes,
        'chapter_index': r.chapterIndex,
        'episode_name': r.episodeName,
        'episode_url': r.episodeUrl,
        'position': r.position.inMilliseconds,
        'updated_at': r.updatedAt.toIso8601String(),
      }, onConflict: 'user_id,source_id,detail_url');
    } catch (_) {}
  }

  /// 从书架删掉：软删除打标记，让其他设备也同步到删除。
  /// 只按 detail_url 匹配（源重导入后 source_id 会变）。
  static Future<void> removeProgress(WatchRecord r) async {
    if (!_ready) return;
    final uid = _uid;
    if (uid == null) return;
    try {
      await SupabaseService.client
          .from('progress')
          .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
          .eq('user_id', uid)
          .eq('detail_url', r.detailUrl);
    } catch (_) {
      // v2 未跑（无 deleted_at 列）：退回物理删
      try {
        await SupabaseService.client
            .from('progress')
            .delete()
            .eq('user_id', uid)
            .eq('detail_url', r.detailUrl);
      } catch (_) {}
    }
  }

  /// 拉取被软删的 detail_url，供 store 从本地剔除（跨设备删除同步）
  static Future<Set<String>> pullDeletedProgressUrls() async {
    if (!_ready) return const {};
    final uid = _uid;
    if (uid == null) return const {};
    try {
      final rows = await SupabaseService.client
          .from('progress')
          .select('detail_url')
          .eq('user_id', uid)
          .not('deleted_at', 'is', null);
      return {for (final r in rows as List) r['detail_url'] as String? ?? ''}
        ..remove('');
    } catch (_) {
      return const {};
    }
  }

  static Future<Set<String>> pullDeletedFavoriteUrls() async {
    if (!_ready) return const {};
    final uid = _uid;
    if (uid == null) return const {};
    try {
      final rows = await SupabaseService.client
          .from('favorites')
          .select('detail_url')
          .eq('user_id', uid)
          .not('deleted_at', 'is', null);
      return {for (final r in rows as List) r['detail_url'] as String? ?? ''}
        ..remove('');
    } catch (_) {
      return const {};
    }
  }

  // ---------------- 搜索历史 ----------------

  /// 覆盖上传当前类型的历史（先删该类型旧的，再插新的）。
  /// 条数少（≤20），整份覆盖最简单，也天然同步了删除和顺序。
  static Future<void> pushHistory(
    SourceKind kind,
    List<String> keywords,
  ) async {
    if (!_ready) return;
    // 两个 await 之间可能切账号，uid 必须在这里一次性快照
    final uid = _uid;
    if (uid == null) return;
    final table = 'search_history';
    final k = _kindText(kind);
    try {
      await SupabaseService.client
          .from(table)
          .delete()
          .eq('user_id', uid)
          .eq('kind', k);
      if (keywords.isEmpty) return;
      final now = DateTime.now().toUtc();
      await SupabaseService.client.from(table).upsert([
        for (var i = 0; i < keywords.length; i++)
          {
            'user_id': uid,
            'kind': k,
            'keyword': keywords[i],
            // 越靠前越新，用序号微调 created_at 保证排序正确
            'created_at': now.subtract(Duration(seconds: i)).toIso8601String(),
          },
      ], onConflict: 'user_id,kind,keyword');
    } catch (_) {}
  }

  /// 拉某一类历史；v2 未建表时返回空，客户端照常用本地数据
  static Future<List<String>> pullHistory(SourceKind kind) async {
    if (!_ready) return const [];
    final uid = _uid;
    if (uid == null) return const [];
    try {
      final rows = await SupabaseService.client
          .from('search_history')
          .select('keyword')
          .eq('user_id', uid)
          .eq('kind', _kindText(kind))
          .order('created_at', ascending: true)
          .limit(20);
      return (rows as List)
          .map((r) => r['keyword'] as String? ?? '')
          .where((s) => s.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<List<WatchRecord>> pullProgress() async {
    if (!_ready) return const [];
    final uid = _uid;
    if (uid == null) return const [];
    try {
      final rows = await SupabaseService.client
          .from('progress')
          .select()
          .eq('user_id', uid)
          .order('updated_at', ascending: false);
      return [
        for (final r in rows as List)
          WatchRecord(
            sourceId: r['source_id'] as String? ?? '',
            sourceName: '',
            title: r['title'] as String? ?? '',
            detailUrl: r['detail_url'] as String? ?? '',
            cover: r['cover'] as String?,
            kind: kindFromJson(r['kind']),
            totalEpisodes: (r['total_episodes'] as num?)?.toInt() ?? 0,
            chapterIndex: (r['chapter_index'] as num?)?.toInt() ?? 0,
            episodeName: r['episode_name'] as String?,
            episodeUrl: r['episode_url'] as String?,
            position: Duration(
              milliseconds: (r['position'] as num?)?.toInt() ?? 0,
            ),
            updatedAt:
                DateTime.tryParse(r['updated_at'] as String? ?? '') ??
                DateTime.now(),
          ),
      ];
    } catch (_) {
      return const [];
    }
  }
}
