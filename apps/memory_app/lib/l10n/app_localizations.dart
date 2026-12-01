import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// No description provided for @yearPairTitle.
  ///
  /// In zh, this message translates to:
  /// **'同一个地方，不同年份'**
  String get yearPairTitle;

  /// No description provided for @yearPairLabel.
  ///
  /// In zh, this message translates to:
  /// **'{year} 年'**
  String yearPairLabel(int year);

  /// No description provided for @storyFactSamePlace.
  ///
  /// In zh, this message translates to:
  /// **'从 {first} 年到 {last} 年，相册里有 {years} 个年份拍下了这个地方。'**
  String storyFactSamePlace(int first, int last, int years);

  /// No description provided for @storyFactAcrossYears.
  ///
  /// In zh, this message translates to:
  /// **'这些影像最早拍于 {first} 年，最近拍于 {last} 年，中间共记录了 {years} 个年份。'**
  String storyFactAcrossYears(int first, int last, int years);

  /// No description provided for @storyFactOneDate.
  ///
  /// In zh, this message translates to:
  /// **'这段记忆里有拍摄日期的影像，都拍于 {date}。'**
  String storyFactOneDate(String date);

  /// No description provided for @storyFactDateRange.
  ///
  /// In zh, this message translates to:
  /// **'这段记忆里最早的拍摄日期是 {first}，最近的是 {last}。'**
  String storyFactDateRange(String first, String last);

  /// No description provided for @appTitle.
  ///
  /// In zh, this message translates to:
  /// **'LifeMovie'**
  String get appTitle;

  /// No description provided for @storyLibraryTitle.
  ///
  /// In zh, this message translates to:
  /// **'我的回忆'**
  String get storyLibraryTitle;

  /// No description provided for @storyLibrarySaved.
  ///
  /// In zh, this message translates to:
  /// **'已保存'**
  String get storyLibrarySaved;

  /// No description provided for @storyLibraryHidden.
  ///
  /// In zh, this message translates to:
  /// **'已隐藏'**
  String get storyLibraryHidden;

  /// No description provided for @storyLibrarySave.
  ///
  /// In zh, this message translates to:
  /// **'留下这段'**
  String get storyLibrarySave;

  /// No description provided for @storyLibraryUnsave.
  ///
  /// In zh, this message translates to:
  /// **'取消保存'**
  String get storyLibraryUnsave;

  /// No description provided for @storyLibraryHide.
  ///
  /// In zh, this message translates to:
  /// **'隐藏这段'**
  String get storyLibraryHide;

  /// No description provided for @storyLibraryRestore.
  ///
  /// In zh, this message translates to:
  /// **'恢复显示'**
  String get storyLibraryRestore;

  /// No description provided for @storyLibraryWriteFailed.
  ///
  /// In zh, this message translates to:
  /// **'未能更新这段回忆，请重试。'**
  String get storyLibraryWriteFailed;

  /// No description provided for @storyLibraryUndo.
  ///
  /// In zh, this message translates to:
  /// **'撤销'**
  String get storyLibraryUndo;

  /// No description provided for @storyLibraryHiddenNotice.
  ///
  /// In zh, this message translates to:
  /// **'这段回忆已隐藏'**
  String get storyLibraryHiddenNotice;

  /// No description provided for @storyLibraryEmptySaved.
  ///
  /// In zh, this message translates to:
  /// **'保存一段回忆后，可以在这里找到它。'**
  String get storyLibraryEmptySaved;

  /// No description provided for @storyLibraryEmptyHidden.
  ///
  /// In zh, this message translates to:
  /// **'当前没有可恢复的回忆。'**
  String get storyLibraryEmptyHidden;

  /// No description provided for @discoveryLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'暂时无法读取回忆，请重试。'**
  String get discoveryLoadFailed;

  /// No description provided for @onboardingTitle.
  ///
  /// In zh, this message translates to:
  /// **'发现相册里那些你已经忘记的故事'**
  String get onboardingTitle;

  /// No description provided for @onboardingSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'你的照片留在设备里。我们先在本地整理时间、地点和记忆线索。'**
  String get onboardingSubtitle;

  /// No description provided for @onboardingCta.
  ///
  /// In zh, this message translates to:
  /// **'开始看看'**
  String get onboardingCta;

  /// No description provided for @onboardingRetry.
  ///
  /// In zh, this message translates to:
  /// **'再试一次'**
  String get onboardingRetry;

  /// No description provided for @permissionUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'当前无法访问照片。你可以在系统设置里重新授权。'**
  String get permissionUnavailable;

  /// No description provided for @limitedPermissionHint.
  ///
  /// In zh, this message translates to:
  /// **'你可以只选择一部分照片开始体验，以后也可以随时增加。'**
  String get limitedPermissionHint;

  /// No description provided for @manageLimitedPhotos.
  ///
  /// In zh, this message translates to:
  /// **'管理已选择的照片'**
  String get manageLimitedPhotos;

  /// No description provided for @indexingTitle.
  ///
  /// In zh, this message translates to:
  /// **'正在整理你的照片'**
  String get indexingTitle;

  /// No description provided for @indexingCount.
  ///
  /// In zh, this message translates to:
  /// **'已整理 {count} 张照片和视频'**
  String indexingCount(int count);

  /// No description provided for @feedDateToday.
  ///
  /// In zh, this message translates to:
  /// **'今天'**
  String get feedDateToday;

  /// No description provided for @feedIntro.
  ///
  /// In zh, this message translates to:
  /// **'今天，我发现了几段故事。'**
  String get feedIntro;

  /// No description provided for @feedSummary.
  ///
  /// In zh, this message translates to:
  /// **'已整理 {total} 个项目 · {photos} 张照片 · {videos} 段视频'**
  String feedSummary(int total, int photos, int videos);

  /// No description provided for @privacySummary.
  ///
  /// In zh, this message translates to:
  /// **'原始照片留在这台设备上。'**
  String get privacySummary;

  /// No description provided for @emptyFeedTitle.
  ///
  /// In zh, this message translates to:
  /// **'还没有发现足够稳定的记忆'**
  String get emptyFeedTitle;

  /// No description provided for @emptyFeedSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'你可以刷新，或在照片权限里增加更多可访问照片。'**
  String get emptyFeedSubtitle;

  /// No description provided for @cardCtaYears.
  ///
  /// In zh, this message translates to:
  /// **'看看这些年'**
  String get cardCtaYears;

  /// No description provided for @cardCtaMemory.
  ///
  /// In zh, this message translates to:
  /// **'看看这段记忆'**
  String get cardCtaMemory;

  /// No description provided for @detailTitle.
  ///
  /// In zh, this message translates to:
  /// **'这段记忆'**
  String get detailTitle;

  /// No description provided for @detailTimeline.
  ///
  /// In zh, this message translates to:
  /// **'时间线'**
  String get detailTimeline;

  /// No description provided for @detailPhotos.
  ///
  /// In zh, this message translates to:
  /// **'{count} 张照片'**
  String detailPhotos(int count);

  /// No description provided for @detailVideos.
  ///
  /// In zh, this message translates to:
  /// **'{count} 段视频'**
  String detailVideos(int count);

  /// No description provided for @detailLocationHint.
  ///
  /// In zh, this message translates to:
  /// **'包含地点线索'**
  String get detailLocationHint;

  /// No description provided for @personTimelineTitle.
  ///
  /// In zh, this message translates to:
  /// **'这些年'**
  String get personTimelineTitle;

  /// No description provided for @memoryLab.
  ///
  /// In zh, this message translates to:
  /// **'Memory Lab'**
  String get memoryLab;

  /// No description provided for @debugOpenLab.
  ///
  /// In zh, this message translates to:
  /// **'打开 Memory Lab'**
  String get debugOpenLab;

  /// No description provided for @samePlaceConsecutiveYears.
  ///
  /// In zh, this message translates to:
  /// **'你已经连续 {count} 年来到这里。'**
  String samePlaceConsecutiveYears(int count);

  /// No description provided for @samePlaceMultipleYears.
  ///
  /// In zh, this message translates to:
  /// **'这个地方在 {count} 个不同年份出现在你的相册里。'**
  String samePlaceMultipleYears(int count);

  /// No description provided for @samePlaceRepeated.
  ///
  /// In zh, this message translates to:
  /// **'这些年，你已经多次回到这里。'**
  String get samePlaceRepeated;

  /// No description provided for @personAcrossYears.
  ///
  /// In zh, this message translates to:
  /// **'这个人从 {firstYear} 年开始出现在你的镜头里。'**
  String personAcrossYears(int firstYear);

  /// No description provided for @personSpanYears.
  ///
  /// In zh, this message translates to:
  /// **'这个人已经在你的相册里跨越了 {span} 年。'**
  String personSpanYears(int span);

  /// No description provided for @firstPersonMemory.
  ///
  /// In zh, this message translates to:
  /// **'这是相册里最早的一组你们合照。'**
  String get firstPersonMemory;

  /// No description provided for @firstPlaceMemory.
  ///
  /// In zh, this message translates to:
  /// **'这是相册里最早记录这个地方的一组照片。'**
  String get firstPlaceMemory;

  /// No description provided for @travelStoryTitle.
  ///
  /// In zh, this message translates to:
  /// **'这 {days} 天，看起来像一段完整的旅程。'**
  String travelStoryTitle(int days);

  /// No description provided for @travelStorySubtitle.
  ///
  /// In zh, this message translates to:
  /// **'{places} 个地点 · {count} 张照片和视频'**
  String travelStorySubtitle(int places, int count);

  /// No description provided for @annualTogetherConsecutive.
  ///
  /// In zh, this message translates to:
  /// **'每年差不多这个时候，这个人都会出现在你的照片里。'**
  String get annualTogetherConsecutive;

  /// No description provided for @annualTogetherRepeated.
  ///
  /// In zh, this message translates to:
  /// **'这些年，差不多这个时候，这个人多次出现在你的照片里。'**
  String get annualTogetherRepeated;

  /// No description provided for @longTermEvolutionSpan.
  ///
  /// In zh, this message translates to:
  /// **'这些照片跨越了 {span} 年。'**
  String longTermEvolutionSpan(int span);

  /// No description provided for @longTermEvolutionMultipleYears.
  ///
  /// In zh, this message translates to:
  /// **'这个地方在你的相册里出现了 {count} 个年份。'**
  String longTermEvolutionMultipleYears(int count);

  /// No description provided for @detailAiPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'正在整理这段记忆……'**
  String get detailAiPlaceholder;

  /// No description provided for @viewerLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法加载图片'**
  String get viewerLoadFailed;

  /// No description provided for @viewerRetry.
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get viewerRetry;

  /// No description provided for @viewerFavorite.
  ///
  /// In zh, this message translates to:
  /// **'收藏'**
  String get viewerFavorite;

  /// No description provided for @viewerShare.
  ///
  /// In zh, this message translates to:
  /// **'分享'**
  String get viewerShare;

  /// No description provided for @viewerInfo.
  ///
  /// In zh, this message translates to:
  /// **'简介'**
  String get viewerInfo;

  /// No description provided for @viewerEdit.
  ///
  /// In zh, this message translates to:
  /// **'编辑'**
  String get viewerEdit;

  /// No description provided for @viewerVideoPlay.
  ///
  /// In zh, this message translates to:
  /// **'播放'**
  String get viewerVideoPlay;

  /// No description provided for @viewerVideoPause.
  ///
  /// In zh, this message translates to:
  /// **'暂停'**
  String get viewerVideoPause;

  /// No description provided for @viewerVideoMute.
  ///
  /// In zh, this message translates to:
  /// **'静音'**
  String get viewerVideoMute;

  /// No description provided for @viewerVideoUnmute.
  ///
  /// In zh, this message translates to:
  /// **'取消静音'**
  String get viewerVideoUnmute;

  /// No description provided for @viewerVideoUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'该视频暂时无法播放'**
  String get viewerVideoUnavailable;

  /// No description provided for @infoTitle.
  ///
  /// In zh, this message translates to:
  /// **'照片信息'**
  String get infoTitle;

  /// No description provided for @infoDate.
  ///
  /// In zh, this message translates to:
  /// **'日期'**
  String get infoDate;

  /// No description provided for @infoTime.
  ///
  /// In zh, this message translates to:
  /// **'时间'**
  String get infoTime;

  /// No description provided for @infoLocation.
  ///
  /// In zh, this message translates to:
  /// **'地点'**
  String get infoLocation;

  /// No description provided for @infoType.
  ///
  /// In zh, this message translates to:
  /// **'类型'**
  String get infoType;

  /// No description provided for @infoSize.
  ///
  /// In zh, this message translates to:
  /// **'尺寸'**
  String get infoSize;

  /// No description provided for @infoDuration.
  ///
  /// In zh, this message translates to:
  /// **'时长'**
  String get infoDuration;

  /// No description provided for @infoMemory.
  ///
  /// In zh, this message translates to:
  /// **'所属记忆'**
  String get infoMemory;

  /// No description provided for @infoTypePhoto.
  ///
  /// In zh, this message translates to:
  /// **'照片'**
  String get infoTypePhoto;

  /// No description provided for @infoTypeVideo.
  ///
  /// In zh, this message translates to:
  /// **'视频'**
  String get infoTypeVideo;

  /// No description provided for @infoTypeLivePhoto.
  ///
  /// In zh, this message translates to:
  /// **'Live Photo'**
  String get infoTypeLivePhoto;

  /// No description provided for @livePhotoUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'暂时无法播放实况，松开后可再试'**
  String get livePhotoUnavailable;

  /// No description provided for @livePhotoHold.
  ///
  /// In zh, this message translates to:
  /// **'按住播放实况'**
  String get livePhotoHold;

  /// No description provided for @livePhotoPlay.
  ///
  /// In zh, this message translates to:
  /// **'播放实况'**
  String get livePhotoPlay;

  /// No description provided for @livePhotoStop.
  ///
  /// In zh, this message translates to:
  /// **'停止播放实况'**
  String get livePhotoStop;

  /// No description provided for @editorCancel.
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get editorCancel;

  /// No description provided for @editorDone.
  ///
  /// In zh, this message translates to:
  /// **'完成'**
  String get editorDone;

  /// No description provided for @editorTabAdjust.
  ///
  /// In zh, this message translates to:
  /// **'调整'**
  String get editorTabAdjust;

  /// No description provided for @editorTabFilter.
  ///
  /// In zh, this message translates to:
  /// **'滤镜'**
  String get editorTabFilter;

  /// No description provided for @editorTabCrop.
  ///
  /// In zh, this message translates to:
  /// **'裁剪'**
  String get editorTabCrop;

  /// No description provided for @editorExposure.
  ///
  /// In zh, this message translates to:
  /// **'曝光'**
  String get editorExposure;

  /// No description provided for @editorBrightness.
  ///
  /// In zh, this message translates to:
  /// **'亮度'**
  String get editorBrightness;

  /// No description provided for @editorContrast.
  ///
  /// In zh, this message translates to:
  /// **'对比度'**
  String get editorContrast;

  /// No description provided for @editorHighlights.
  ///
  /// In zh, this message translates to:
  /// **'高光'**
  String get editorHighlights;

  /// No description provided for @editorShadows.
  ///
  /// In zh, this message translates to:
  /// **'阴影'**
  String get editorShadows;

  /// No description provided for @editorSaturation.
  ///
  /// In zh, this message translates to:
  /// **'饱和度'**
  String get editorSaturation;

  /// No description provided for @editorWarmth.
  ///
  /// In zh, this message translates to:
  /// **'色温'**
  String get editorWarmth;

  /// No description provided for @editorFilterNone.
  ///
  /// In zh, this message translates to:
  /// **'原片'**
  String get editorFilterNone;

  /// No description provided for @editorFilterVivid.
  ///
  /// In zh, this message translates to:
  /// **'鲜明'**
  String get editorFilterVivid;

  /// No description provided for @editorFilterWarm.
  ///
  /// In zh, this message translates to:
  /// **'暖调'**
  String get editorFilterWarm;

  /// No description provided for @editorFilterCool.
  ///
  /// In zh, this message translates to:
  /// **'冷调'**
  String get editorFilterCool;

  /// No description provided for @editorFilterMono.
  ///
  /// In zh, this message translates to:
  /// **'黑白'**
  String get editorFilterMono;

  /// No description provided for @editorRotateLeft.
  ///
  /// In zh, this message translates to:
  /// **'向左旋转'**
  String get editorRotateLeft;

  /// No description provided for @editorRotateRight.
  ///
  /// In zh, this message translates to:
  /// **'向右旋转'**
  String get editorRotateRight;

  /// No description provided for @editorStraighten.
  ///
  /// In zh, this message translates to:
  /// **'拉直'**
  String get editorStraighten;

  /// No description provided for @editorAspectFree.
  ///
  /// In zh, this message translates to:
  /// **'自由'**
  String get editorAspectFree;

  /// No description provided for @editorAspectSquare.
  ///
  /// In zh, this message translates to:
  /// **'方形'**
  String get editorAspectSquare;

  /// No description provided for @editorReset.
  ///
  /// In zh, this message translates to:
  /// **'还原'**
  String get editorReset;

  /// No description provided for @dateClusterTitle.
  ///
  /// In zh, this message translates to:
  /// **'这几天留下了很多照片。'**
  String get dateClusterTitle;

  /// No description provided for @samePlaceTitle.
  ///
  /// In zh, this message translates to:
  /// **'这里有一段值得回看的记忆。'**
  String get samePlaceTitle;

  /// No description provided for @yearRecapTitle.
  ///
  /// In zh, this message translates to:
  /// **'{year} 年，有很多值得回看的片段。'**
  String yearRecapTitle(int year);

  /// No description provided for @longTermEvolutionTitle.
  ///
  /// In zh, this message translates to:
  /// **'这些照片记录了一段时间的变化。'**
  String get longTermEvolutionTitle;

  /// No description provided for @annualTogetherTitle.
  ///
  /// In zh, this message translates to:
  /// **'每年差不多这个时候，都有一组相似的记录。'**
  String get annualTogetherTitle;

  /// No description provided for @samePlaceAcrossYearsTitle.
  ///
  /// In zh, this message translates to:
  /// **'你已经连续几年来到这里。'**
  String get samePlaceAcrossYearsTitle;

  /// No description provided for @navDiscover.
  ///
  /// In zh, this message translates to:
  /// **'发现'**
  String get navDiscover;

  /// No description provided for @navTimeline.
  ///
  /// In zh, this message translates to:
  /// **'时光'**
  String get navTimeline;

  /// No description provided for @navSearch.
  ///
  /// In zh, this message translates to:
  /// **'搜索'**
  String get navSearch;

  /// No description provided for @discoverForYou.
  ///
  /// In zh, this message translates to:
  /// **'今天，我想给你看这些。'**
  String get discoverForYou;

  /// No description provided for @discoverContinue.
  ///
  /// In zh, this message translates to:
  /// **'继续回看'**
  String get discoverContinue;

  /// No description provided for @discoverStories.
  ///
  /// In zh, this message translates to:
  /// **'这些故事，可能你还没注意过'**
  String get discoverStories;

  /// No description provided for @discoverNoResults.
  ///
  /// In zh, this message translates to:
  /// **'当前筛选下没有找到记忆。'**
  String get discoverNoResults;

  /// No description provided for @sectionRecent.
  ///
  /// In zh, this message translates to:
  /// **'最近发现'**
  String get sectionRecent;

  /// No description provided for @sectionPeople.
  ///
  /// In zh, this message translates to:
  /// **'人物'**
  String get sectionPeople;

  /// No description provided for @sectionPlaces.
  ///
  /// In zh, this message translates to:
  /// **'地点'**
  String get sectionPlaces;

  /// No description provided for @sectionTrips.
  ///
  /// In zh, this message translates to:
  /// **'旅途'**
  String get sectionTrips;

  /// No description provided for @sectionYears.
  ///
  /// In zh, this message translates to:
  /// **'年份'**
  String get sectionYears;

  /// No description provided for @sectionFirstMemories.
  ///
  /// In zh, this message translates to:
  /// **'初见'**
  String get sectionFirstMemories;

  /// No description provided for @sectionTogether.
  ///
  /// In zh, this message translates to:
  /// **'每年相聚'**
  String get sectionTogether;

  /// No description provided for @sectionEvolution.
  ///
  /// In zh, this message translates to:
  /// **'成长变化'**
  String get sectionEvolution;

  /// No description provided for @memoryTypeRevisit.
  ///
  /// In zh, this message translates to:
  /// **'故地重游'**
  String get memoryTypeRevisit;

  /// No description provided for @memoryTypeGathering.
  ///
  /// In zh, this message translates to:
  /// **'聚会时光'**
  String get memoryTypeGathering;

  /// No description provided for @filterPlacePrefix.
  ///
  /// In zh, this message translates to:
  /// **'地点'**
  String get filterPlacePrefix;

  /// No description provided for @filterPerson.
  ///
  /// In zh, this message translates to:
  /// **'这个人'**
  String get filterPerson;

  /// No description provided for @filterPhotos.
  ///
  /// In zh, this message translates to:
  /// **'照片'**
  String get filterPhotos;

  /// No description provided for @filterVideos.
  ///
  /// In zh, this message translates to:
  /// **'视频'**
  String get filterVideos;

  /// No description provided for @filterFavorites.
  ///
  /// In zh, this message translates to:
  /// **'收藏'**
  String get filterFavorites;

  /// No description provided for @filterClearAll.
  ///
  /// In zh, this message translates to:
  /// **'清除全部'**
  String get filterClearAll;

  /// No description provided for @filterSheetTitle.
  ///
  /// In zh, this message translates to:
  /// **'筛选'**
  String get filterSheetTitle;

  /// No description provided for @filterGroupTime.
  ///
  /// In zh, this message translates to:
  /// **'时间'**
  String get filterGroupTime;

  /// No description provided for @filterGroupPlace.
  ///
  /// In zh, this message translates to:
  /// **'地点'**
  String get filterGroupPlace;

  /// No description provided for @filterGroupMemory.
  ///
  /// In zh, this message translates to:
  /// **'记忆类型'**
  String get filterGroupMemory;

  /// No description provided for @filterGroupMedia.
  ///
  /// In zh, this message translates to:
  /// **'媒体'**
  String get filterGroupMedia;

  /// No description provided for @filterApply.
  ///
  /// In zh, this message translates to:
  /// **'查看结果'**
  String get filterApply;

  /// No description provided for @sortRecommended.
  ///
  /// In zh, this message translates to:
  /// **'推荐'**
  String get sortRecommended;

  /// No description provided for @sortNewest.
  ///
  /// In zh, this message translates to:
  /// **'最新'**
  String get sortNewest;

  /// No description provided for @sortOldest.
  ///
  /// In zh, this message translates to:
  /// **'最早'**
  String get sortOldest;

  /// No description provided for @sortMostPhotos.
  ///
  /// In zh, this message translates to:
  /// **'照片最多'**
  String get sortMostPhotos;

  /// No description provided for @searchHint.
  ///
  /// In zh, this message translates to:
  /// **'搜索年份、地点、故事…'**
  String get searchHint;

  /// No description provided for @searchFilters.
  ///
  /// In zh, this message translates to:
  /// **'高级筛选'**
  String get searchFilters;

  /// No description provided for @searchNoResults.
  ///
  /// In zh, this message translates to:
  /// **'没有匹配的记忆，换个词试试。'**
  String get searchNoResults;

  /// No description provided for @timelineEmpty.
  ///
  /// In zh, this message translates to:
  /// **'整理完成后，你的时间线会出现在这里。'**
  String get timelineEmpty;

  /// No description provided for @timelineMonth.
  ///
  /// In zh, this message translates to:
  /// **'{month} 月'**
  String timelineMonth(int month);

  /// No description provided for @placeAssetCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 张照片和视频'**
  String placeAssetCount(int count);

  /// No description provided for @personNeutralLabel.
  ///
  /// In zh, this message translates to:
  /// **'这个人'**
  String get personNeutralLabel;

  /// No description provided for @personPhotoCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 张照片和视频'**
  String personPhotoCount(int count);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
