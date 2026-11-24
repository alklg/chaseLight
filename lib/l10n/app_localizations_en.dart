// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class LEn extends L {
  LEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'Chase Light';

  @override
  String get tabVideo => 'Shows';

  @override
  String get tabNovel => 'Books';

  @override
  String get searchVideoHint => 'Search shows';

  @override
  String get searchNovelHint => 'Search title or author';

  @override
  String get setupSource => 'Add a content source';

  @override
  String get watching => 'Watching';

  @override
  String get shelf => 'Shelf';

  @override
  String get emptyVideoTitle => 'Nothing in progress';

  @override
  String get emptyVideoBody =>
      'Search for something — what you watch gets saved here';

  @override
  String get emptyNovelTitle => 'Shelf is empty';

  @override
  String get emptyNovelBody => 'Search for a book — what you read stays here';

  @override
  String get searchTitle => 'Search';

  @override
  String get searchAction => 'Search';

  @override
  String get searchEmptyHint => 'Type a keyword, or paste a detail page URL';

  @override
  String get browseSource => 'Browse this source';

  @override
  String get recentSearches => 'Recent';

  @override
  String get clearAll => 'Clear';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get sectionAppearance => 'Appearance';

  @override
  String get themeColor => 'Accent';

  @override
  String get readerBackground => 'Reader background';

  @override
  String get downloadBook => 'Download book';

  @override
  String downloadProgress(Object done, Object total) {
    return 'Downloading $done/$total';
  }

  @override
  String get downloadChapterFailed => '[chapter failed]';

  @override
  String get downloadFailed => 'Download failed: ';

  @override
  String get downloads => 'Downloads';

  @override
  String get downloadQueued => 'Added to download queue';

  @override
  String get downloadEmpty => 'No downloads yet';

  @override
  String get downloadEmptyShort => 'No tasks';

  @override
  String get dlQueued => 'Queued';

  @override
  String get dlPreparing => 'Preparing…';

  @override
  String dlRunning(Object done, Object total) {
    return 'Downloading $done/$total';
  }

  @override
  String dlDone(Object done) {
    return 'Done · $done chapters';
  }

  @override
  String get dlFailed => 'Download failed';

  @override
  String dlActive(Object n) {
    return '$n tasks in progress';
  }

  @override
  String get downloadExport => 'Export to file';

  @override
  String get searching => 'Searching…';

  @override
  String get searchTimeout => 'Search timed out';

  @override
  String get spentLessMinute => '<1 min';

  @override
  String spentMinutes(Object n) {
    return '$n min';
  }

  @override
  String spentHours(Object n) {
    return '$n h';
  }

  @override
  String spentHoursMinutes(Object h, Object m) {
    return '$h h $m m';
  }

  @override
  String get readTime => 'Reading time';

  @override
  String get watchTime => 'Watching time';

  @override
  String get totalReading => 'Total reading';

  @override
  String get totalWatching => 'Total watching';

  @override
  String get removeFromShelf => 'Remove from shelf?';

  @override
  String get removeFromShelfHint =>
      'Reading progress and favorite will both be deleted.';

  @override
  String get deleteAction => 'Delete';

  @override
  String get removeFromWatching => 'Remove from watching?';

  @override
  String get removeFromWatchingHint =>
      'Watch progress and favorite will both be deleted.';

  @override
  String get wallpaper => 'Wallpaper';

  @override
  String get darkMode => 'Dark mode';

  @override
  String get language => 'Language';

  @override
  String get sectionNotify => 'Notifications';

  @override
  String get sectionData => 'Data';

  @override
  String get sectionAbout => 'About';

  @override
  String get version => 'Version';

  @override
  String get account => 'Account';

  @override
  String get profileTitle => 'Profile card';

  @override
  String get statFavorites => 'Saved';

  @override
  String get statWatching => 'Watching';

  @override
  String get statDays => 'Days';

  @override
  String get infoGender => 'Gender';

  @override
  String get infoBirthday => 'Birthday';

  @override
  String get infoEmail => 'Email';

  @override
  String get infoJoined => 'Joined';

  @override
  String get genderUnset => 'Not set';

  @override
  String get genderMale => 'Male';

  @override
  String get genderFemale => 'Female';

  @override
  String get genderSecret => 'Private';

  @override
  String get editProfile => 'Edit profile';

  @override
  String get fieldNickname => 'Nickname';

  @override
  String get fieldSignature => 'Bio';

  @override
  String get signatureHint => 'One line about you';

  @override
  String get noSignature => 'No bio yet';

  @override
  String get empty => 'Not set';

  @override
  String get save => 'Save';

  @override
  String get cancel => 'Cancel';

  @override
  String get confirm => 'OK';

  @override
  String get delete => 'Delete';

  @override
  String get done => 'Done';

  @override
  String get copy => 'Copy';

  @override
  String get copied => 'Copied';

  @override
  String get retry => 'Retry';

  @override
  String get loading => 'Loading';

  @override
  String get loginWelcome => 'Welcome back';

  @override
  String get loginCreate => 'Create account';

  @override
  String get loginSub => 'Sign in to sync your shows and reading progress';

  @override
  String get signupSub =>
      'All you need is an email and password — nickname can change anytime';

  @override
  String get login => 'Sign in';

  @override
  String get signup => 'Sign up';

  @override
  String get hintEmail => 'Email address';

  @override
  String get hintPassword => 'Password';

  @override
  String get hintConfirm => 'Confirm password';

  @override
  String get haveAccount => 'Already have an account?';

  @override
  String get noAccount => 'No account yet?';

  @override
  String get toLogin => 'Sign in';

  @override
  String get toSignup => 'Sign up';

  @override
  String get errEmail => 'That email doesn\'t look right';

  @override
  String get errPasswordShort => 'Password needs at least 6 characters';

  @override
  String get errPasswordMismatch => 'Passwords don\'t match';

  @override
  String get errNeedVerify =>
      'Account created — confirm your email, then sign in';

  @override
  String get cloudSync => 'Sign in to sync';

  @override
  String get cloudOn => 'Cloud connected';

  @override
  String get cloudOffHint => 'Favorites and progress follow your account';

  @override
  String get signOut => 'Sign out';

  @override
  String get langZh => '简体中文';

  @override
  String get langEn => 'English';

  @override
  String get wallpaperTitle => 'Wallpaper';

  @override
  String get fromGallery => 'From library';

  @override
  String get builtin => 'Built-in';

  @override
  String get sourceTitle => 'Sources';

  @override
  String get sourceAdd => 'Add source';

  @override
  String get sourceEmpty => 'No sources yet';

  @override
  String get detailContinue => 'Continue';

  @override
  String get detailStart => 'Start from episode one';

  @override
  String get inShelf => 'Added to shelf';

  @override
  String get removed => 'Removed';

  @override
  String get appearance => 'Appearance';

  @override
  String get darkNow => 'Dark right now';

  @override
  String get lightNow => 'Light right now';

  @override
  String get galleryImage => 'From library';

  @override
  String get builtinWallpaper => 'Built-in';

  @override
  String get defaultGlow => 'Default glow';

  @override
  String get sourceManage => 'Manage sources';

  @override
  String get noSourceImported => 'None imported';

  @override
  String get reading => 'Reading';

  @override
  String get others => 'Others';

  @override
  String get clearHistory => 'Clear search history';

  @override
  String get noRecord => 'No records';

  @override
  String get historyCleared => 'Search history cleared';

  @override
  String get about => 'About';

  @override
  String get sourceRules => 'Source rules';

  @override
  String get sourceRulesHint => 'Plain JSON config, exportable';

  @override
  String get counting => 'Counting…';

  @override
  String get noCache => 'No cache yet';

  @override
  String get clearNovelCache => 'Clear novel cache?';

  @override
  String get clearNovelCacheBody =>
      'Cached chapters will be deleted. Reading progress is kept. You\'ll need network to fetch again.';

  @override
  String get clear => 'Clear';

  @override
  String get cacheCleared => 'Cache cleared';

  @override
  String get novelCache => 'Novel cache';

  @override
  String get clearing => 'Clearing…';

  @override
  String get edit => 'Edit';

  @override
  String get cover => 'Cover';

  @override
  String get copiedId => 'ID copied';

  @override
  String get kindVideo => 'Shows';

  @override
  String get kindNovel => 'Books';

  @override
  String get searchBookHint => 'Search books';

  @override
  String get browseHint2 => 'See what\'s in this source';

  @override
  String get searchNoResult => 'Nothing in this source';

  @override
  String get failed => 'Failed';

  @override
  String get pressEnterToSearch => 'Press enter to search';

  @override
  String get searchingAll => 'Searching all sources…';

  @override
  String get openWeb => 'Open in browser';

  @override
  String get continueRead => 'Keep reading';

  @override
  String get continueWatch => 'Keep watching';

  @override
  String get catalog => 'Contents';

  @override
  String get episodes => 'Episodes';

  @override
  String get ascending => 'Oldest first';

  @override
  String get descending => 'Newest first';

  @override
  String get openWebDirect => 'Open in browser';

  @override
  String get episodeUnit => 'ep';

  @override
  String get chapterUnit => 'ch';

  @override
  String get exportAll => 'Export all sources';

  @override
  String get copiedToClipboard => 'Copied to clipboard';

  @override
  String get onlySearch => 'Search only';

  @override
  String get supportCatalog => 'Catalog';

  @override
  String get supportEpisodes => 'Episodes';

  @override
  String get directPlay => 'Direct stream';

  @override
  String get webSniff => 'Web sniff';

  @override
  String get deleteSourceQ => 'Delete this source?';

  @override
  String get noNovelSource => 'No book sources yet';

  @override
  String get noVideoSource => 'No show sources yet';

  @override
  String get importSource => 'Import source';

  @override
  String get ruleSyntax => 'Rule syntax';

  @override
  String get syntaxHint =>
      'Rules are written as  selector@attr\nh1                 text\na.title@href       link\nimg@data-src       cover\n@text  /  @href    the item\'s own text or link\n\nWhen play.type is web, the player page is handed to the in-app browser to sniff the real video URL; when direct, play.url is used to extract m3u8 from the page.';

  @override
  String get addSource => 'Add source';

  @override
  String importedWithSkip(Object k, Object n) {
    return 'Imported $n, skipped $k unsupported';
  }

  @override
  String get uploadImageFailed => 'Upload failed — saved on this device only';

  @override
  String get importFromFile => 'Import from file';

  @override
  String get fileReadFailed => 'Couldn\'t read the file';

  @override
  String get importHint =>
      'Accepts a single object, an array, or an object with a sources field';

  @override
  String get example => 'Example';

  @override
  String get genReadRule => 'Generate reading rules';

  @override
  String get genPlayRule => 'Generate playback rules';

  @override
  String get genHint =>
      'Generates search, detail and content rules for the common MacCMS layout — add it and it works. If a rule misses, paste the exported JSON and fix it.';

  @override
  String get processing => 'Working…';

  @override
  String get genAndAdd => 'Generate and add';

  @override
  String get domainHint => 'Enter a domain';

  @override
  String get preparePlaying => 'Preparing…';

  @override
  String get somethingWrong => 'Something went wrong';

  @override
  String get capturing =>
      'Capturing stream URL · if nothing happens, tap play in the page';

  @override
  String get lastChapter => 'This is the last chapter';

  @override
  String get chapterNoContent => 'No text captured for this chapter';

  @override
  String get chapterRuleHint =>
      'The source\'s chapter.content selector may not match this site';

  @override
  String get nextChapter => 'Next';

  @override
  String get offline => 'Offline';

  @override
  String get prevChapter => 'Previous';

  @override
  String get bookEnd => 'The End';

  @override
  String get typography => 'Typography';

  @override
  String get stop => 'Stop';

  @override
  String get fontSize => 'Text size';

  @override
  String get pageTurn => 'Paging';

  @override
  String get pageLeftRight => 'Swipe left/right';

  @override
  String get pageScroll => 'Scroll';

  @override
  String get cache => 'Cache';

  @override
  String get alreadyOffline => 'Saved offline';

  @override
  String get cacheWholeBook => 'Cache whole book';

  @override
  String get bgColor => 'Background';

  @override
  String get searchChapter => 'Search chapters';

  @override
  String get noMatchingChapter => 'No matching chapters';

  @override
  String get noEpisodeList =>
      'This source didn\'t return a chapter list — check detail.episodes';

  @override
  String get noBrowseRule => 'This source has no browse rule';

  @override
  String get noCategoryContent => 'Nothing in this category';

  @override
  String get reachEnd => 'That\'s all';

  @override
  String get accountTitle => 'Account';

  @override
  String get noSyncNote =>
      'Accounts live on this device only — no password, no sync.\nReal cross-device sync needs a backend; this screen won\'t change when it comes.';

  @override
  String get signOutShort => 'Sign out';

  @override
  String get currentLocation => 'Current location';

  @override
  String get fetchingWeather => 'Fetching weather…';

  @override
  String get changeCity => 'Change city';

  @override
  String get todayHighLow => 'Today high / low';

  @override
  String get precipChance => 'Precipitation';

  @override
  String get humidity => 'Humidity';

  @override
  String get windSpeed => 'Wind';

  @override
  String get uvIndex => 'UV index';

  @override
  String get weatherSource =>
      'Data from Open-Meteo, refreshed every 30 minutes';

  @override
  String get pickCity => 'Pick a city';

  @override
  String get useCurrentLocation => 'Use current location';

  @override
  String get sourceDeletedBook => 'The source for this book was removed';

  @override
  String get sourceDeletedVideo => 'The source for this show was removed';

  @override
  String get emptyShelfHint => 'Books you read will show up here';

  @override
  String get emptyWatchingHint => 'Shows you watch will show up here';

  @override
  String get noSourceConfigured => 'No sources';

  @override
  String get restoreDefault => 'Reset to default';

  @override
  String get currentGalleryImage => 'Current: library photo';

  @override
  String get pickFromGallery => 'Pick from library';

  @override
  String get useOwnPhoto => 'Use your own photo as background';

  @override
  String get wallpaperNote =>
      'Built-in wallpapers are drawn in code, so they add nothing to the bundle. Cards pick up the wallpaper\'s color; the reader and player are unaffected.';

  @override
  String get srcTimeout =>
      'Request timed out — check the network or try another source';

  @override
  String get srcNetwork => 'Network error — try again in a moment';

  @override
  String get srcNoBrowseRule => 'This source has no browse rule';

  @override
  String get errSearchList =>
      'Source is missing search.list — needs a CSS selector matching each result';

  @override
  String get errSearchName =>
      'Source is missing search.name, e.g. \".title@text\"';

  @override
  String get errEpisodes =>
      'Source is missing detail.episodes, e.g. \".play-list a\"';

  @override
  String get errBrowseList => 'Source is missing browse.list';

  @override
  String get errBrowseName => 'Source is missing browse.name';

  @override
  String get errName => 'Source is missing the name field';

  @override
  String get errBaseUrl => 'Source is missing the baseUrl field';

  @override
  String get errSearch => 'Source is missing the search field';

  @override
  String get errKw =>
      'searchUrl must mark the keyword position with the kw placeholder';

  @override
  String get langSystem => 'System';

  @override
  String historyCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count records',
      one: '1 record',
    );
    return '$_temp0';
  }

  @override
  String cacheUsedKb(Object size) {
    return '$size KB used';
  }

  @override
  String cacheUsedMb(Object size) {
    return '$size MB used';
  }

  @override
  String get importAction => 'Import';

  @override
  String videoCountPill(Object count) {
    return 'Shows $count';
  }

  @override
  String novelCountPill(Object count) {
    return 'Books $count';
  }

  @override
  String deleteSourceBodyNamed(Object name) {
    return 'The config for “$name” will be removed. Watch history is kept.';
  }

  @override
  String get sourcesEmptyBody =>
      'Paste a source config (JSON) to start searching.\nShows, books and comics are managed separately.';

  @override
  String sourceAdded(Object name) {
    return 'Added $name';
  }

  @override
  String sourcesImported(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Imported $count sources',
      one: 'Imported 1 source',
    );
    return '$_temp0';
  }

  @override
  String get pasteJson => 'Paste JSON';

  @override
  String get sourceTemplateName => 'Sample source';

  @override
  String get noUsableVideoSource => 'No show source available';

  @override
  String get noUsableNovelSource => 'No book source available';

  @override
  String get addVideoSourceHint => 'Add a show source on the Sources page';

  @override
  String get addNovelSourceHint => 'Add a book source on the Sources page';

  @override
  String noResultFor(Object kw) {
    return 'Nothing found for “$kw”';
  }

  @override
  String get tryAnotherKeyword =>
      'Try another keyword, or check whether the source works';

  @override
  String resultsSummary(num hits, num sources) {
    String _temp0 = intl.Intl.pluralLogic(
      hits,
      locale: localeName,
      other: '$hits results',
      one: '1 result',
    );
    String _temp1 = intl.Intl.pluralLogic(
      sources,
      locale: localeName,
      other: '$sources sources',
      one: '1 source',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String resultsSummaryFailed(num failed, num hits) {
    String _temp0 = intl.Intl.pluralLogic(
      hits,
      locale: localeName,
      other: '$hits results',
      one: '1 result',
    );
    String _temp1 = intl.Intl.pluralLogic(
      failed,
      locale: localeName,
      other: '$failed sources failed',
      one: '1 source failed',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String resultItemCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0';
  }

  @override
  String sourcesOnline(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sources online',
      one: '1 source online',
    );
    return '$_temp0';
  }

  @override
  String chapterTotal(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chapters',
      one: '1 chapter',
    );
    return '$_temp0';
  }

  @override
  String episodeTotal(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodes',
      one: '1 episode',
    );
    return '$_temp0';
  }

  @override
  String get detailNoEpisodes =>
      'The detail rule returned no episodes — open the page and pick one';

  @override
  String lastReadChapter(Object n) {
    return 'Left at chapter $n';
  }

  @override
  String lastWatched(Object position) {
    return 'Left at $position';
  }

  @override
  String charCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count characters',
      one: '1 character',
    );
    return '$_temp0';
  }

  @override
  String cachingProgress(Object done, Object total) {
    return 'Caching $done / $total';
  }

  @override
  String cachedAll(Object total) {
    return 'Cached all $total chapters';
  }

  @override
  String cachedProgress(Object done, Object total) {
    return 'Cached $done / $total chapters';
  }

  @override
  String chapterCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chapters',
      one: '1 chapter',
    );
    return '$_temp0';
  }

  @override
  String currentChapter(Object n) {
    return 'Now $n';
  }

  @override
  String get themeColorNote =>
      'Each accent has one value for dark and one for light — same hue, retuned brightness, so it never glares or fades out.';

  @override
  String get demoButton => 'Button';

  @override
  String get demoOutline => 'Outline';

  @override
  String joinedOnDate(Object date) {
    return 'Joined $date';
  }

  @override
  String webLoadFailed(Object msg) {
    return 'Page failed to load: $msg';
  }

  @override
  String playFailed(Object msg) {
    return 'Playback failed: $msg';
  }

  @override
  String pickImageFailed(Object msg) {
    return 'Couldn\'t pick that image: $msg';
  }

  @override
  String cityCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cities',
      one: '1 city',
    );
    return '$_temp0';
  }

  @override
  String get errImportEmpty => 'Nothing to import';

  @override
  String errImportJson(Object msg) {
    return 'Invalid JSON: $msg';
  }

  @override
  String get errImportNoSources => 'No source config found';

  @override
  String errImportSourceAt(Object index, Object msg) {
    return 'Source #$index: $msg';
  }

  @override
  String get errDomainEmpty => 'Enter a site address first';

  @override
  String get errNotUrl => 'That doesn\'t look like a URL';

  @override
  String get errDomainBad => 'That domain looks off — e.g. abc.com';

  @override
  String get errBadCredentials => 'Wrong email or password';

  @override
  String get errAlreadyRegistered => 'That email is already registered';

  @override
  String get errEmailUnconfirmed =>
      'Email not confirmed — open the link in your inbox';

  @override
  String get timeJustNow => 'Just now';

  @override
  String minutesAgo(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count min ago',
      one: '1 min ago',
    );
    return '$_temp0';
  }

  @override
  String hoursAgo(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours ago',
      one: '1 hour ago',
    );
    return '$_temp0';
  }

  @override
  String get timeYesterday => 'Yesterday';

  @override
  String daysAgo(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days ago',
      one: '1 day ago',
    );
    return '$_temp0';
  }

  @override
  String progressNotStarted(Object time) {
    return 'Not started · $time';
  }

  @override
  String chapterProgress(Object n, Object total) {
    return 'Chapter $n of $total';
  }

  @override
  String chapterAt(Object n) {
    return 'Chapter $n';
  }

  @override
  String get episodeNotStarted => 'Not started';

  @override
  String get favAdded => 'Saved to favorites';

  @override
  String get favRemoved => 'Removed from favorites';

  @override
  String get cloudAccountNote =>
      'Your profile, favorites and progress live in the cloud. Sign in with the same email on another device and they come back.';

  @override
  String get wallpaperStore => 'Wallpaper store';

  @override
  String get wallpaperApplied => 'Wallpaper applied';

  @override
  String get storeEmpty => 'No wallpapers yet.';

  @override
  String get chooseImage => 'Choose';

  @override
  String get myWallpapers => 'My wallpapers';

  @override
  String get deleteWallpaperQ => 'Remove this wallpaper?';

  @override
  String get lineHeight => 'Line spacing';

  @override
  String get editSourceTitle => 'Edit source';

  @override
  String get fieldAvatarColor => 'Avatar color';

  @override
  String get forgotPassword => 'Forgot password?';

  @override
  String get resetTitle => 'Reset password';

  @override
  String get resetHint =>
      'Enter the email you signed up with and we\'ll send a reset link.';

  @override
  String get resetSent => 'Reset link sent — check your inbox';

  @override
  String get newPassword => 'New password';

  @override
  String get resetNewHint =>
      'Set a new password and use it next time you sign in.';

  @override
  String get resetExpired =>
      'This link has expired. Go back and request a new one.';

  @override
  String get resetDone => 'Password updated';

  @override
  String get send => 'Send';

  @override
  String get deleteAccount => 'Delete account';

  @override
  String get deleteAccountQ => 'Delete your account?';

  @override
  String get deleteAccountBody =>
      'Your account, favorites and progress will be permanently deleted.';

  @override
  String get deleteAccountFailed =>
      'Couldn\'t delete the account — try again later';

  @override
  String get switchSource => 'Switch source';

  @override
  String get switchSearching => 'Searching other sources…';

  @override
  String get switchEmpty => 'No matching title on other sources';

  @override
  String get switchFailed => 'Couldn\'t switch source — try another';

  @override
  String switchDone(Object name) {
    return 'Switched to $name';
  }

  @override
  String get switchAccount => 'Switch account';

  @override
  String get addAccount => 'Add account';

  @override
  String get currentAccount => 'Current account';

  @override
  String get switchAccountHint =>
      'Your current account stays signed in, so you can switch back.';

  @override
  String get switchAccountFailed => 'Couldn\'t switch account — sign in again';

  @override
  String get accountRemoved => 'Account removed';

  @override
  String get switchAccountEmpty => 'No other accounts — add one to switch';

  @override
  String get tabComic => 'Comics';

  @override
  String get kindComic => 'Comics';

  @override
  String get searchComicHint => 'Search comic titles';

  @override
  String get shelfComic => 'Comics shelf';

  @override
  String get emptyComicHint => 'Comics you read will show up here';

  @override
  String get continueComic => 'Keep reading';

  @override
  String get removeFromComic => 'Remove from comics?';

  @override
  String get removeFromComicHint =>
      'This comic\'s progress and favorite will be deleted.';

  @override
  String comicCountPill(Object count) {
    return 'Comics $count';
  }

  @override
  String get noComicSource => 'No comic sources yet';

  @override
  String get noUsableComicSource => 'No usable comic sources';

  @override
  String get addComicSourceHint =>
      'Add a comic source in Settings → Sources first';

  @override
  String get sourceDeletedComic => 'This comic source was removed';

  @override
  String get comicNoImages => 'No images found in this chapter';

  @override
  String get comicRuleHint => 'Check the image selector for this chapter';

  @override
  String get genGalleryRule => 'Generate comic rules';

  @override
  String comicTotal(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chapters',
      one: '1 chapter',
    );
    return '$_temp0';
  }

  @override
  String get totalComicReading => 'Comics';

  @override
  String get importSourcesFromAccount => 'Import this account\'s sources';

  @override
  String get importSourcesEmpty => 'No sources saved for this account yet';

  @override
  String importSourcesFrom(Object count, Object name) {
    return 'Imported $count sources from $name';
  }
}
