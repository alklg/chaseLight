# 追光 · Chase Light

影视与小说追更客户端。App 本身不内置任何内容，条目来自用户自行导入的内容源；登录后方可进入，收藏、观看/阅读进度、时长与源配置通过 Supabase 多端同步。

Android / iOS 包名均为 `com.chase.light`。

## 功能

- **内容发现**：影视 / 小说双模式，多源并行搜索（18 秒全局截止），支持按站点分类浏览与翻页。
- **详情与目录**：选集列表落盘缓存，二次打开先出内容、后台再刷新；阅读器切章不再闪 loading。
- **播放**：mp4 直链与 m3u8 分片；WebView 嗅探真实地址；全屏手势（左侧亮度、右侧音量、长按 1.5 倍速）；跨源搜同名按集数对齐换源。
- **下载**：常驻队列 + 下载列表，断点续传，失败退避重试，m3u8 分片合并。
- **阅读**：多套底色、正文缓存、上下章连续阅读。
- **内容源**：CSS 选择器规则源，以及苹果 CMS `api.php/provide/vod` 采集接口源；支持按站点附加请求头；可从剪贴板或文件导入、导出 JSON；随账号云同步。
- **账号**：注册 / 登录、找回密码（深链 `com.chase.light://auth/reset`）、注销；资料头像、昵称、签名、生日、性别、封面；阅读 / 观看时长统计。
- **个性化**：深浅色、主题色、内置壁纸与壁纸商店、取色适配、天气栏；中英双语。

## 技术栈

Flutter / Dart 3.12 · Provider · Supabase Flutter · WebView Flutter + Video Player · html + fast_gbk（页面解析） · SharedPreferences + path_provider（本地缓存） · flutter_localizations + intl。

## 本地运行

需要 Flutter SDK 3.12.2 或更高版本，Android 用 Android Studio，iOS 用 Xcode。

```bash
flutter pub get
flutter run
```

打包：

```bash
flutter build apk --release
flutter build ios --release
```

首次启动且没有任何源时，会自动加入内置的「汉典古籍」小说示例源（公有领域）；影视源需要自行导入。

## 账号与后端

客户端已内置一个 Supabase 项目的 URL 与 publishable key，写在 `lib/services/supabase_service.dart` 顶部。publishable/anon key 按设计就是公开值，可直接打包进客户端；它配合行级安全（RLS）限制数据访问。

要换成自己的 Supabase 项目：

1. 修改 `SupabaseService.url` 与 `anonKey`。
2. 在 SQL Editor 执行 [`docs/supabase_schema.sql`](docs/supabase_schema.sql)，建 `profiles` / `favorites` / `progress` / `sources` / `wallpapers` 表、RLS 策略与 Storage 桶。
3. 按 [`docs/account-setup.md`](docs/account-setup.md) 完成三处后台配置：头像存储策略、找回密码的 Redirect URL、`delete-account` Edge Function。

数据按 `auth.uid()` 隔离：每个用户只能读写自己的数据；壁纸商店只读，由后台维护。

## 内容源格式

源是一份 JSON。影视源和小说源用 CSS 选择器描述怎么从页面取数据；写了 `api` 则整条改走采集接口，不再需要页面规则。

最小影视源：

```json
{
  "name": "示例影视源",
  "baseUrl": "https://example.com",
  "searchUrl": "https://example.com/search?q={kw}",
  "search": {
    "list": ".result-item",
    "name": ".title a",
    "link": ".title a@href",
    "cover": "img@data-src"
  },
  "detail": {
    "episodes": ".episode-list a",
    "episodeName": "@text",
    "episodeLink": "@href"
  },
  "play": { "type": "direct", "url": "video@src" }
}
```

最小小说源：

```json
{
  "name": "示例小说源",
  "kind": "novel",
  "baseUrl": "https://example.com",
  "searchUrl": "https://example.com/search?kw={kw}",
  "search": { "list": ".book", "name": "h3 a", "link": "h3 a@href" },
  "detail": {
    "episodes": ".chapter a",
    "episodeName": "@text",
    "episodeLink": "@href"
  },
  "chapter": { "content": "#content" }
}
```

采集接口源只需 `name` + `api`：

```json
{
  "name": "示例采集站",
  "api": "https://example.com/api.php/provide/vod"
}
```

规则写法：`css选择器@属性名`，属性省略时取文本；`@href` 表示取当前条目自身的 href。`searchUrl` 必须包含 `{kw}`。可选字段还有 `browse`（分类浏览）、`headers`（UA / Referer）、`enabled`、`id`；完整字段定义见 [`lib/models/media_source.dart`](lib/models/media_source.dart)。

导入入口在「设置 → 内容源 → 源管理」（首次无源时首页也有入口），可粘贴 JSON、选文件，也可把现有源一键复制到剪贴板备份。

## 目录结构

```text
lib/
  main.dart / app.dart        启动引导、主题装配、登录闸门、深链处理
  pages/                      各功能页面
  models/                     数据模型与源规则定义
  services/
    store.dart                本地状态与数据（收藏、进度、时长、源等）
    rule_engine.dart          规则解析、搜索 / 详情 / 正文抓取
    foreign_source.dart       第三方源格式转换
    supabase_service.dart     账号、数据库与 Storage
    sync_service.dart         云端读写
    downloads.dart            下载队列
    detail_cache.dart / novel_cache.dart   详情页与正文缓存
  theme/  widgets/  wallpapers/  reader/  l10n/
docs/                         建表脚本、账号配置、UI 规范
supabase/functions/           注销账号的 Edge Function
test/ tool/ assets/           测试、图标生成脚本、图标资源
```

## 测试现状

`flutter test` 可运行，但覆盖有限：`test/widget_test.dart` 是项目初始化时的模板遗留（引用了已不存在的 `MyApp`），`test/search_concurrency_test.dart` 是本地抓取性能脚本、依赖写死的样例文件路径。常规改动以真机 / 模拟器手动验证为主。

## 相关文档

- [UI 开发规范](docs/UI_GUIDE.md)——颜色、卡片、间距、字号及新增页面检查清单
- [账号相关的外部配置](docs/account-setup.md)
- [Supabase 建表脚本](docs/supabase_schema.sql)
