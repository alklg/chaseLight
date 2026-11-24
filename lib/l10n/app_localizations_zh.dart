// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class LZh extends L {
  LZh([String locale = 'zh']) : super(locale);

  @override
  String get appName => '追光';

  @override
  String get tabVideo => '追剧';

  @override
  String get tabNovel => '看书';

  @override
  String get searchVideoHint => '搜剧名';

  @override
  String get searchNovelHint => '搜书名或作者';

  @override
  String get setupSource => '先导入一个内容源';

  @override
  String get watching => '在追';

  @override
  String get shelf => '书架';

  @override
  String get emptyVideoTitle => '还没有在追的剧';

  @override
  String get emptyVideoBody => '搜一个试试，看过会自动记在这里';

  @override
  String get emptyNovelTitle => '书架还空着';

  @override
  String get emptyNovelBody => '搜一本书，读过的会留在这里';

  @override
  String get searchTitle => '搜索';

  @override
  String get searchAction => '搜索';

  @override
  String get searchEmptyHint => '输入关键词，或粘贴详情页地址';

  @override
  String get browseSource => '看看这个源有什么';

  @override
  String get recentSearches => '最近搜过';

  @override
  String get clearAll => '清空';

  @override
  String get settingsTitle => '设置';

  @override
  String get sectionAppearance => '外观';

  @override
  String get themeColor => '主题色';

  @override
  String get readerBackground => '阅读器背景';

  @override
  String get downloadBook => '下载全书';

  @override
  String downloadProgress(Object done, Object total) {
    return '正在下载 $done/$total 章';
  }

  @override
  String get downloadChapterFailed => '[本章抓取失败]';

  @override
  String get downloadFailed => '下载失败：';

  @override
  String get downloads => '下载';

  @override
  String get downloadQueued => '已加入下载队列';

  @override
  String get downloadEmpty => '还没有下载任务';

  @override
  String get downloadEmptyShort => '暂无任务';

  @override
  String get dlQueued => '排队中';

  @override
  String get dlPreparing => '准备中…';

  @override
  String dlRunning(Object done, Object total) {
    return '下载中 $done/$total 章';
  }

  @override
  String dlDone(Object done) {
    return '已完成 · $done 章';
  }

  @override
  String get dlFailed => '下载失败';

  @override
  String dlActive(Object n) {
    return '$n 个任务进行中';
  }

  @override
  String get downloadExport => '导出到文件';

  @override
  String get searching => '搜索中…';

  @override
  String get searchTimeout => '搜索超时';

  @override
  String get spentLessMinute => '不足 1 分钟';

  @override
  String spentMinutes(Object n) {
    return '$n 分钟';
  }

  @override
  String spentHours(Object n) {
    return '$n 小时';
  }

  @override
  String spentHoursMinutes(Object h, Object m) {
    return '$h 小时 $m 分';
  }

  @override
  String get readTime => '阅读时长';

  @override
  String get watchTime => '观看时长';

  @override
  String get totalReading => '总阅读';

  @override
  String get totalWatching => '总观看';

  @override
  String get removeFromShelf => '移出书架？';

  @override
  String get removeFromShelfHint => '这本书的阅读进度和收藏都会被删除。';

  @override
  String get deleteAction => '删除';

  @override
  String get removeFromWatching => '移出在看？';

  @override
  String get removeFromWatchingHint => '这部剧的观看进度和收藏都会被删除。';

  @override
  String get wallpaper => '壁纸';

  @override
  String get darkMode => '深色模式';

  @override
  String get language => '语言';

  @override
  String get sectionNotify => '提醒';

  @override
  String get sectionData => '数据';

  @override
  String get sectionAbout => '关于';

  @override
  String get version => '版本';

  @override
  String get account => '账号';

  @override
  String get profileTitle => '交友卡片';

  @override
  String get statFavorites => '收藏';

  @override
  String get statWatching => '在追';

  @override
  String get statDays => '天';

  @override
  String get infoGender => '性别';

  @override
  String get infoBirthday => '生日';

  @override
  String get infoEmail => '邮箱';

  @override
  String get infoJoined => '加入';

  @override
  String get genderUnset => '未设置';

  @override
  String get genderMale => '男';

  @override
  String get genderFemale => '女';

  @override
  String get genderSecret => '保密';

  @override
  String get editProfile => '编辑资料';

  @override
  String get fieldNickname => '昵称';

  @override
  String get fieldSignature => '签名';

  @override
  String get signatureHint => '一句话介绍自己';

  @override
  String get noSignature => '还没写签名';

  @override
  String get empty => '未填';

  @override
  String get save => '保存';

  @override
  String get cancel => '取消';

  @override
  String get confirm => '确定';

  @override
  String get delete => '删除';

  @override
  String get done => '完成';

  @override
  String get copy => '复制';

  @override
  String get copied => '已复制';

  @override
  String get retry => '重试';

  @override
  String get loading => '加载中';

  @override
  String get loginWelcome => '欢迎回来';

  @override
  String get loginCreate => '创建账号';

  @override
  String get loginSub => '登录后自动同步你的追剧与阅读进度';

  @override
  String get signupSub => '只需邮箱和密码，昵称之后随时能改';

  @override
  String get login => '登录';

  @override
  String get signup => '注册';

  @override
  String get hintEmail => '邮箱地址';

  @override
  String get hintPassword => '登录密码';

  @override
  String get hintConfirm => '确认密码';

  @override
  String get haveAccount => '已经有账号了？';

  @override
  String get noAccount => '还没有账号？';

  @override
  String get toLogin => '去登录';

  @override
  String get toSignup => '注册一个';

  @override
  String get errEmail => '邮箱格式不对';

  @override
  String get errPasswordShort => '密码至少 6 位';

  @override
  String get errPasswordMismatch => '两次密码不一致';

  @override
  String get errNeedVerify => '账号已创建，去邮箱点确认链接后再登录';

  @override
  String get cloudSync => '登录以同步';

  @override
  String get cloudOn => '已连接云端';

  @override
  String get cloudOffHint => '收藏和进度跟着账号走，换设备也能拿回来';

  @override
  String get signOut => '退出';

  @override
  String get langZh => '简体中文';

  @override
  String get langEn => 'English';

  @override
  String get wallpaperTitle => '壁纸';

  @override
  String get fromGallery => '从相册选';

  @override
  String get builtin => '内置';

  @override
  String get sourceTitle => '内容源';

  @override
  String get sourceAdd => '添加源';

  @override
  String get sourceEmpty => '还没有内容源';

  @override
  String get detailContinue => '继续';

  @override
  String get detailStart => '从第一集开始';

  @override
  String get inShelf => '已加入书架';

  @override
  String get removed => '已移出';

  @override
  String get appearance => '外观';

  @override
  String get darkNow => '当前是深色';

  @override
  String get lightNow => '当前是浅色';

  @override
  String get galleryImage => '相册图片';

  @override
  String get builtinWallpaper => '内置壁纸';

  @override
  String get defaultGlow => '默认光晕';

  @override
  String get sourceManage => '源管理';

  @override
  String get noSourceImported => '还没有导入';

  @override
  String get reading => '阅读';

  @override
  String get others => '其他';

  @override
  String get clearHistory => '清除搜索历史';

  @override
  String get noRecord => '没有记录';

  @override
  String get historyCleared => '搜索历史已清空';

  @override
  String get about => '关于';

  @override
  String get sourceRules => '源规则';

  @override
  String get sourceRulesHint => '纯 JSON 配置，可导出分享';

  @override
  String get counting => '统计中…';

  @override
  String get noCache => '还没有缓存';

  @override
  String get clearNovelCache => '清除小说缓存？';

  @override
  String get clearNovelCacheBody => '缓存的章节全部删掉，阅读进度保留。之后需要重新联网抓。';

  @override
  String get clear => '清除';

  @override
  String get cacheCleared => '缓存已清除';

  @override
  String get novelCache => '小说缓存';

  @override
  String get clearing => '清理中…';

  @override
  String get edit => '编辑';

  @override
  String get cover => '背景';

  @override
  String get copiedId => '已复制 ID';

  @override
  String get kindVideo => '影视';

  @override
  String get kindNovel => '小说';

  @override
  String get searchBookHint => '搜书名';

  @override
  String get browseHint2 => '看看这个源有什么';

  @override
  String get searchNoResult => '这个源没有结果';

  @override
  String get failed => '失败';

  @override
  String get pressEnterToSearch => '回车开始搜索';

  @override
  String get searchingAll => '正在各个源里搜…';

  @override
  String get openWeb => '打开网页';

  @override
  String get continueRead => '继续读';

  @override
  String get continueWatch => '继续看';

  @override
  String get catalog => '目录';

  @override
  String get episodes => '选集';

  @override
  String get ascending => '正序';

  @override
  String get descending => '倒序';

  @override
  String get openWebDirect => '直接开网页';

  @override
  String get episodeUnit => '集';

  @override
  String get chapterUnit => '章';

  @override
  String get exportAll => '导出全部源';

  @override
  String get copiedToClipboard => '已复制到剪贴板';

  @override
  String get onlySearch => '仅搜索';

  @override
  String get supportCatalog => '支持目录';

  @override
  String get supportEpisodes => '支持选集';

  @override
  String get directPlay => '直链播放';

  @override
  String get webSniff => '网页嗅探';

  @override
  String get deleteSourceQ => '删除这个源？';

  @override
  String get noNovelSource => '还没有小说源';

  @override
  String get noVideoSource => '还没有影视源';

  @override
  String get importSource => '导入源';

  @override
  String get ruleSyntax => '规则写法';

  @override
  String get syntaxHint =>
      '取值规则统一写成  选择器@属性\nh1                 取文本\na.title@href       取链接\nimg@data-src       取封面\n@text  /  @href    取条目自身的文本或链接\n\nplay.type 为 web 时，播放页交给内置浏览器嗅探真实视频地址；为 direct 时用 play.url 从页面里直接抽 m3u8。';

  @override
  String get addSource => '添加内容源';

  @override
  String importedWithSkip(Object k, Object n) {
    return '导入 $n 个，跳过 $k 个不支持的源';
  }

  @override
  String get uploadImageFailed => '上传失败，图片只保存在本机';

  @override
  String get importFromFile => '从文件导入';

  @override
  String get fileReadFailed => '文件读取失败';

  @override
  String get importHint => '支持单个对象、数组，或带 sources 字段的对象';

  @override
  String get example => '示例';

  @override
  String get genReadRule => '生成阅读规则';

  @override
  String get genPlayRule => '生成播放规则';

  @override
  String get genHint =>
      '会按最常见的苹果CMS结构生成搜索、详情和正文规则，加上就能用；哪条抓不到，再用「粘 JSON」把导出的配置改掉。';

  @override
  String get processing => '处理中…';

  @override
  String get genAndAdd => '生成并添加';

  @override
  String get domainHint => '填个域名';

  @override
  String get preparePlaying => '准备播放…';

  @override
  String get somethingWrong => '出错了';

  @override
  String get capturing => '正在捕捉播放地址 · 没反应就点网页里的播放键';

  @override
  String get lastChapter => '已经是最后一章了';

  @override
  String get chapterNoContent => '这一章没抓到正文';

  @override
  String get chapterRuleHint => '源里的 chapter.content 选择器可能对不上这个站';

  @override
  String get nextChapter => '下一章';

  @override
  String get offline => '离线';

  @override
  String get prevChapter => '上一章';

  @override
  String get bookEnd => '全书完';

  @override
  String get typography => '排版';

  @override
  String get stop => '停止';

  @override
  String get fontSize => '字号';

  @override
  String get pageTurn => '翻页';

  @override
  String get pageLeftRight => '左右翻页';

  @override
  String get pageScroll => '上下滚动';

  @override
  String get cache => '缓存';

  @override
  String get alreadyOffline => '已离线';

  @override
  String get cacheWholeBook => '缓存全书';

  @override
  String get bgColor => '底色';

  @override
  String get searchChapter => '搜章节名';

  @override
  String get noMatchingChapter => '没有匹配的章节';

  @override
  String get noEpisodeList => '这个源没有解析出章节列表，检查一下 detail.episodes';

  @override
  String get noBrowseRule => '这个源没有配置浏览规则';

  @override
  String get noCategoryContent => '这个分类下没有内容';

  @override
  String get reachEnd => '到底了';

  @override
  String get accountTitle => '账号';

  @override
  String get noSyncNote => '账号只存在这台设备上，没有密码也不同步。\n真要做跨设备同步，得接后端——那时候这个界面不用改。';

  @override
  String get signOutShort => '退出';

  @override
  String get currentLocation => '当前位置';

  @override
  String get fetchingWeather => '正在取天气…';

  @override
  String get changeCity => '换城市';

  @override
  String get todayHighLow => '今日最高 / 最低';

  @override
  String get precipChance => '降水概率';

  @override
  String get humidity => '湿度';

  @override
  String get windSpeed => '风速';

  @override
  String get uvIndex => '紫外线指数';

  @override
  String get weatherSource => '数据来自 Open-Meteo，每 30 分钟更新一次';

  @override
  String get pickCity => '选城市';

  @override
  String get useCurrentLocation => '使用当前位置';

  @override
  String get sourceDeletedBook => '这本书的源已经被删掉了';

  @override
  String get sourceDeletedVideo => '这个剧的源已经被删掉了';

  @override
  String get emptyShelfHint => '读过的书会记在这里';

  @override
  String get emptyWatchingHint => '看过的剧会记在这里';

  @override
  String get noSourceConfigured => '未配置源';

  @override
  String get restoreDefault => '恢复默认';

  @override
  String get currentGalleryImage => '当前：相册图片';

  @override
  String get pickFromGallery => '从相册选一张';

  @override
  String get useOwnPhoto => '用自己的照片当背景';

  @override
  String get wallpaperNote => '内置壁纸都是代码画的，不占包体。卡片会透出壁纸的颜色，阅读器和播放器不受影响。';

  @override
  String get srcTimeout => '请求超时，检查网络或换个源';

  @override
  String get srcNetwork => '网络错误，稍后再试';

  @override
  String get srcNoBrowseRule => '这个源没有配置浏览规则';

  @override
  String get errSearchList => '源缺少 search.list：需要一个能匹配每条结果的 CSS 选择器';

  @override
  String get errSearchName => '源缺少 search.name：例如 \".title@text\"';

  @override
  String get errEpisodes => '源缺少 detail.episodes：例如 \".play-list a\"';

  @override
  String get errBrowseList => '源缺少 browse.list';

  @override
  String get errBrowseName => '源缺少 browse.name';

  @override
  String get errName => '源缺少 name 字段';

  @override
  String get errBaseUrl => '源缺少 baseUrl 字段';

  @override
  String get errSearch => '源缺少 search 字段';

  @override
  String get errKw => 'searchUrl 里要用 kw 占位标记关键词位置';

  @override
  String get langSystem => '跟随系统';

  @override
  String historyCount(num count) {
    return '$count 条';
  }

  @override
  String cacheUsedKb(Object size) {
    return '已用 $size KB';
  }

  @override
  String cacheUsedMb(Object size) {
    return '已用 $size MB';
  }

  @override
  String get importAction => '导入';

  @override
  String videoCountPill(Object count) {
    return '追剧 $count';
  }

  @override
  String novelCountPill(Object count) {
    return '看书 $count';
  }

  @override
  String deleteSourceBodyNamed(Object name) {
    return '「$name」的配置会被移除，观看记录不受影响。';
  }

  @override
  String get sourcesEmptyBody => '把源配置（JSON）粘进来就能开始搜索。\n影视、小说和漫画分开管理，各自独立生效。';

  @override
  String sourceAdded(Object name) {
    return '已添加 $name';
  }

  @override
  String sourcesImported(num count) {
    return '已导入 $count 个源';
  }

  @override
  String get pasteJson => '粘 JSON';

  @override
  String get sourceTemplateName => '示例源';

  @override
  String get noUsableVideoSource => '没有可用的影视源';

  @override
  String get noUsableNovelSource => '没有可用的小说源';

  @override
  String get addVideoSourceHint => '去内容源页面加一个影视源';

  @override
  String get addNovelSourceHint => '去内容源页面加一个小说源';

  @override
  String noResultFor(Object kw) {
    return '没有搜到「$kw」';
  }

  @override
  String get tryAnotherKeyword => '换个关键词，或者检查源是否可用';

  @override
  String resultsSummary(num hits, num sources) {
    return '$hits 个结果 · $sources 个源';
  }

  @override
  String resultsSummaryFailed(num failed, num hits) {
    return '$hits 个结果 · $failed 个源出错';
  }

  @override
  String resultItemCount(num count) {
    return '$count 个';
  }

  @override
  String sourcesOnline(num count) {
    return '$count 个源在线';
  }

  @override
  String chapterTotal(num count) {
    return '共 $count 章';
  }

  @override
  String episodeTotal(num count) {
    return '共 $count 集';
  }

  @override
  String get detailNoEpisodes => '这个源的详情规则没抓到剧集，可以直接打开播放页自己选';

  @override
  String lastReadChapter(Object n) {
    return '上次读到第 $n 章';
  }

  @override
  String lastWatched(Object position) {
    return '上次看到 $position';
  }

  @override
  String charCount(num count) {
    return '$count 字';
  }

  @override
  String cachingProgress(Object done, Object total) {
    return '正在缓存 $done / $total';
  }

  @override
  String cachedAll(Object total) {
    return '已缓存全 $total 章';
  }

  @override
  String cachedProgress(Object done, Object total) {
    return '已缓存 $done / $total 章';
  }

  @override
  String chapterCount(num count) {
    return '$count 章';
  }

  @override
  String currentChapter(Object n) {
    return '当前 $n';
  }

  @override
  String get themeColorNote =>
      '深色和浅色各配了一套色值，同一个名字在两种底色下都是同一支颜色，亮度会自动调过，不会亮到刺眼，也不会暗到看不清。';

  @override
  String get demoButton => '按钮';

  @override
  String get demoOutline => '描边';

  @override
  String joinedOnDate(Object date) {
    return '加入于 $date';
  }

  @override
  String webLoadFailed(Object msg) {
    return '网页加载失败：$msg';
  }

  @override
  String playFailed(Object msg) {
    return '播放失败：$msg';
  }

  @override
  String pickImageFailed(Object msg) {
    return '选图失败：$msg';
  }

  @override
  String cityCount(num count) {
    return '$count 个城市';
  }

  @override
  String get errImportEmpty => '内容为空';

  @override
  String errImportJson(Object msg) {
    return 'JSON 格式错误：$msg';
  }

  @override
  String get errImportNoSources => '没有找到任何源配置';

  @override
  String errImportSourceAt(Object index, Object msg) {
    return '第 $index 个源有问题：$msg';
  }

  @override
  String get errDomainEmpty => '先填个站点地址';

  @override
  String get errNotUrl => '这不像一个网址';

  @override
  String get errDomainBad => '域名看起来不对，例如 abc.com';

  @override
  String get errBadCredentials => '邮箱或密码不对';

  @override
  String get errAlreadyRegistered => '这个邮箱已经注册过了';

  @override
  String get errEmailUnconfirmed => '邮箱还没验证，去收件箱点一下';

  @override
  String get timeJustNow => '刚刚';

  @override
  String minutesAgo(num count) {
    return '$count 分钟前';
  }

  @override
  String hoursAgo(num count) {
    return '$count 小时前';
  }

  @override
  String get timeYesterday => '昨天';

  @override
  String daysAgo(num count) {
    return '$count 天前';
  }

  @override
  String progressNotStarted(Object time) {
    return '还没开始 · $time';
  }

  @override
  String chapterProgress(Object n, Object total) {
    return '第 $n 章 / 共 $total 章';
  }

  @override
  String chapterAt(Object n) {
    return '第 $n 章';
  }

  @override
  String get episodeNotStarted => '未开始';

  @override
  String get favAdded => '已收藏';

  @override
  String get favRemoved => '已取消收藏';

  @override
  String get cloudAccountNote => '账号资料和追剧、阅读进度都存在云端。换设备登录同一个邮箱，收藏、在追和进度会自己回来。';

  @override
  String get wallpaperStore => '壁纸商店';

  @override
  String get wallpaperApplied => '已设为壁纸';

  @override
  String get storeEmpty => '商店还没有壁纸。';

  @override
  String get chooseImage => '选择';

  @override
  String get myWallpapers => '我的壁纸';

  @override
  String get deleteWallpaperQ => '删除这张壁纸？';

  @override
  String get lineHeight => '行距';

  @override
  String get editSourceTitle => '编辑源';

  @override
  String get fieldAvatarColor => '头像颜色';

  @override
  String get forgotPassword => '忘记密码？';

  @override
  String get resetTitle => '重置密码';

  @override
  String get resetHint => '输入注册邮箱，我们会发一封重置链接过去。';

  @override
  String get resetSent => '重置链接已发送，去邮箱点开';

  @override
  String get newPassword => '新密码';

  @override
  String get resetNewHint => '设置一个新密码，下次用它登录。';

  @override
  String get resetExpired => '这个链接已经失效了，回登录页重新发一次。';

  @override
  String get resetDone => '密码已更新';

  @override
  String get send => '发送';

  @override
  String get deleteAccount => '注销账号';

  @override
  String get deleteAccountQ => '确定注销账号？';

  @override
  String get deleteAccountBody => '账号、收藏和进度会被永久删除，不能恢复。';

  @override
  String get deleteAccountFailed => '注销失败，请稍后再试';

  @override
  String get switchSource => '换源';

  @override
  String get switchSearching => '正在其它源里找…';

  @override
  String get switchEmpty => '其它源里没找到同名资源';

  @override
  String get switchFailed => '换源失败，再试一个';

  @override
  String switchDone(Object name) {
    return '已换到 $name';
  }

  @override
  String get switchAccount => '切换账号';

  @override
  String get addAccount => '添加账号';

  @override
  String get currentAccount => '当前账号';

  @override
  String get switchAccountHint => '切走时会保留当前账号的登录状态，可以直接切回来。';

  @override
  String get switchAccountFailed => '切换失败，请重新登录';

  @override
  String get accountRemoved => '已移除账号';

  @override
  String get switchAccountEmpty => '没有其他账号，添加一个吧';

  @override
  String get tabComic => '看漫画';

  @override
  String get kindComic => '漫画';

  @override
  String get searchComicHint => '搜漫画名';

  @override
  String get shelfComic => '漫画架';

  @override
  String get emptyComicHint => '看过的漫画会记在这里';

  @override
  String get continueComic => '继续看';

  @override
  String get removeFromComic => '从漫画列表移除？';

  @override
  String get removeFromComicHint => '这部漫画的进度和收藏都会被删除。';

  @override
  String comicCountPill(Object count) {
    return '漫画 $count';
  }

  @override
  String get noComicSource => '还没有漫画源';

  @override
  String get noUsableComicSource => '没有可用的漫画源';

  @override
  String get addComicSourceHint => '先去「设置 → 内容源」加一个漫画源';

  @override
  String get sourceDeletedComic => '漫画源已被删除';

  @override
  String get comicNoImages => '这一话没解析出图片';

  @override
  String get comicRuleHint => '检查一下这一话的图片选择器';

  @override
  String get genGalleryRule => '生成漫画规则';

  @override
  String comicTotal(num count) {
    return '共 $count 话';
  }

  @override
  String get totalComicReading => '看漫画';

  @override
  String get importSourcesFromAccount => '导入这个账号的内容源';

  @override
  String get importSourcesEmpty => '这个账号还没有存过内容源';

  @override
  String importSourcesFrom(Object count, Object name) {
    return '已从 $name 导入 $count 个源';
  }
}
