import '../models/drama.dart';
import '../models/media_source.dart';
import 'supabase_service.dart';

/// 收藏与进度的云同步。
///
/// 设计原则：**静默失败**。没登录、没网、表没建，一律吞掉异常——
/// 本地数据永远是主数据，云端只是副本。同步坏了不能让 App 用不了。
class SyncService {
  static bool get _ready =>
      SupabaseService.available && SupabaseService.signedIn;

  static String? get _uid => SupabaseService.user?.id;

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
    try {
      await SupabaseService.client.from('profiles').upsert({
        'id': _uid,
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
  static String _timeTable(String kind) =>
      kind == 'novel' ? 'novel_time' : 'video_time';

  static Future<void> pushMediaTime({
    required String kind,
    required String sourceId,
    required String detailUrl,
    required String title,
    required int seconds,
  }) async {
    if (!_ready) return;
    try {
      await SupabaseService.client.from(_timeTable(kind)).upsert({
        'user_id': _uid,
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
    try {
      final rows = await SupabaseService.client
          .from(_timeTable(kind))
          .select('detail_url,source_id,title,seconds')
          .eq('user_id', _uid!);
      return (rows as List).cast<Map<String, dynamic>>();
    } catch (_) {
      return const [];
    }
  }

  /// 阅读/观看总时长，直接存 profiles 两列（换设备以较大值为准）
  static Future<void> pushStats({required int read, required int watch}) async {
    if (!_ready) return;
    try {
      await SupabaseService.client
          .from('profiles')
          .update({'read_seconds': read, 'watch_seconds': watch})
          .eq('id', _uid!);
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> pullProfile() async {
    if (!_ready) return null;
    try {
      return await SupabaseService.client
          .from('profiles')
          .select()
          .eq('id', _uid!)
          .maybeSingle();
    } catch (_) {
      return null;
    }
  }

  // ---------------- 收藏 ----------------

  static Future<void> pushFavorite(FavoriteItem f) async {
    if (!_ready) return;
    try {
      await SupabaseService.client.from('favorites').upsert({
        'user_id': _uid,
        'source_id': f.sourceId,
        'source_name': f.sourceName,
        'title': f.title,
        'detail_url': f.detailUrl,
        'cover': f.cover,
        'kind': f.kind == SourceKind.novel ? 'novel' : 'video',
      }, onConflict: 'user_id,source_id,detail_url');
    } catch (_) {
      // 静默：表没建、没网、权限不足都走这里
    }
  }

  static Future<void> removeFavorite(FavoriteItem f) async {
    if (!_ready) return;
    try {
      await SupabaseService.client
          .from('favorites')
          .delete()
          .eq('user_id', _uid!)
          .eq('detail_url', f.detailUrl);
    } catch (_) {}
  }

  static Future<List<FavoriteItem>> pullFavorites() async {
    if (!_ready) return const [];
    try {
      final rows = await SupabaseService.client
          .from('favorites')
          .select()
          .eq('user_id', _uid!)
          .order('created_at', ascending: false);
      return [
        for (final r in rows as List)
          FavoriteItem(
            sourceId: r['source_id'] as String? ?? '',
            sourceName: r['source_name'] as String? ?? '',
            title: r['title'] as String? ?? '',
            detailUrl: r['detail_url'] as String? ?? '',
            cover: r['cover'] as String?,
            kind: (r['kind'] as String?) == 'novel'
                ? SourceKind.novel
                : SourceKind.video,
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
    try {
      await SupabaseService.client.from('progress').upsert({
        'user_id': _uid,
        'source_id': r.sourceId,
        'detail_url': r.detailUrl,
        'title': r.title,
        'cover': r.cover,
        'kind': r.kind == SourceKind.novel ? 'novel' : 'video',
        'total_episodes': r.totalEpisodes,
        'chapter_index': r.chapterIndex,
        'episode_name': r.episodeName,
        'episode_url': r.episodeUrl,
        'updated_at': r.updatedAt.toIso8601String(),
      }, onConflict: 'user_id,source_id,detail_url');
    } catch (_) {}
  }

  /// 从书架删掉时，云端的进度也要删，否则下次启动又被合并回来
  static Future<void> removeProgress(WatchRecord r) async {
    if (!_ready) return;
    try {
      await SupabaseService.client
          .from('progress')
          .delete()
          .eq('user_id', _uid!)
          // 只按 detail_url 删：源重新导入后 source_id 会变，
          // 按旧 id 匹配不到，记录会变成孤儿又被合并回来
          .eq('detail_url', r.detailUrl);
    } catch (_) {}
  }

  static Future<List<WatchRecord>> pullProgress() async {
    if (!_ready) return const [];
    try {
      final rows = await SupabaseService.client
          .from('progress')
          .select()
          .eq('user_id', _uid!)
          .order('updated_at', ascending: false);
      return [
        for (final r in rows as List)
          WatchRecord(
            sourceId: r['source_id'] as String? ?? '',
            sourceName: '',
            title: r['title'] as String? ?? '',
            detailUrl: r['detail_url'] as String? ?? '',
            cover: r['cover'] as String?,
            kind: (r['kind'] as String?) == 'novel'
                ? SourceKind.novel
                : SourceKind.video,
            totalEpisodes: (r['total_episodes'] as num?)?.toInt() ?? 0,
            chapterIndex: (r['chapter_index'] as num?)?.toInt() ?? 0,
            episodeName: r['episode_name'] as String?,
            episodeUrl: r['episode_url'] as String?,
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
