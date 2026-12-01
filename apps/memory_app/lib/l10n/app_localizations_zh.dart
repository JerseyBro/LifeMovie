// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get yearPairTitle => '同一个地方，不同年份';

  @override
  String yearPairLabel(int year) {
    return '$year 年';
  }

  @override
  String storyFactSamePlace(int first, int last, int years) {
    return '从 $first 年到 $last 年，相册里有 $years 个年份拍下了这个地方。';
  }

  @override
  String storyFactAcrossYears(int first, int last, int years) {
    return '这些影像最早拍于 $first 年，最近拍于 $last 年，中间共记录了 $years 个年份。';
  }

  @override
  String storyFactOneDate(String date) {
    return '这段记忆里有拍摄日期的影像，都拍于 $date。';
  }

  @override
  String storyFactDateRange(String first, String last) {
    return '这段记忆里最早的拍摄日期是 $first，最近的是 $last。';
  }

  @override
  String get appTitle => 'LifeMovie';

  @override
  String get storyLibraryTitle => '我的回忆';

  @override
  String get storyLibrarySaved => '已保存';

  @override
  String get storyLibraryHidden => '已隐藏';

  @override
  String get storyLibrarySave => '留下这段';

  @override
  String get storyLibraryUnsave => '取消保存';

  @override
  String get storyLibraryHide => '隐藏这段';

  @override
  String get storyLibraryRestore => '恢复显示';

  @override
  String get storyLibraryWriteFailed => '未能更新这段回忆，请重试。';

  @override
  String get storyLibraryUndo => '撤销';

  @override
  String get storyLibraryHiddenNotice => '这段回忆已隐藏';

  @override
  String get storyLibraryEmptySaved => '保存一段回忆后，可以在这里找到它。';

  @override
  String get storyLibraryEmptyHidden => '当前没有可恢复的回忆。';

  @override
  String get discoveryLoadFailed => '暂时无法读取回忆，请重试。';

  @override
  String get onboardingTitle => '发现相册里那些你已经忘记的故事';

  @override
  String get onboardingSubtitle => '你的照片留在设备里。我们先在本地整理时间、地点和记忆线索。';

  @override
  String get onboardingCta => '开始看看';

  @override
  String get onboardingRetry => '再试一次';

  @override
  String get permissionUnavailable => '当前无法访问照片。你可以在系统设置里重新授权。';

  @override
  String get limitedPermissionHint => '你可以只选择一部分照片开始体验，以后也可以随时增加。';

  @override
  String get manageLimitedPhotos => '管理已选择的照片';

  @override
  String get indexingTitle => '正在整理你的照片';

  @override
  String indexingCount(int count) {
    return '已整理 $count 张照片和视频';
  }

  @override
  String get feedDateToday => '今天';

  @override
  String get feedIntro => '今天，我发现了几段故事。';

  @override
  String feedSummary(int total, int photos, int videos) {
    return '已整理 $total 个项目 · $photos 张照片 · $videos 段视频';
  }

  @override
  String get privacySummary => '原始照片留在这台设备上。';

  @override
  String get emptyFeedTitle => '还没有发现足够稳定的记忆';

  @override
  String get emptyFeedSubtitle => '你可以刷新，或在照片权限里增加更多可访问照片。';

  @override
  String get cardCtaYears => '看看这些年';

  @override
  String get cardCtaMemory => '看看这段记忆';

  @override
  String get detailTitle => '这段记忆';

  @override
  String get detailTimeline => '时间线';

  @override
  String detailPhotos(int count) {
    return '$count 张照片';
  }

  @override
  String detailVideos(int count) {
    return '$count 段视频';
  }

  @override
  String get detailLocationHint => '包含地点线索';

  @override
  String get personTimelineTitle => '这些年';

  @override
  String get memoryLab => 'Memory Lab';

  @override
  String get debugOpenLab => '打开 Memory Lab';

  @override
  String samePlaceConsecutiveYears(int count) {
    return '你已经连续 $count 年来到这里。';
  }

  @override
  String samePlaceMultipleYears(int count) {
    return '这个地方在 $count 个不同年份出现在你的相册里。';
  }

  @override
  String get samePlaceRepeated => '这些年，你已经多次回到这里。';

  @override
  String personAcrossYears(int firstYear) {
    return '这个人从 $firstYear 年开始出现在你的镜头里。';
  }

  @override
  String personSpanYears(int span) {
    return '这个人已经在你的相册里跨越了 $span 年。';
  }

  @override
  String get firstPersonMemory => '这是相册里最早的一组你们合照。';

  @override
  String get firstPlaceMemory => '这是相册里最早记录这个地方的一组照片。';

  @override
  String travelStoryTitle(int days) {
    return '这 $days 天，看起来像一段完整的旅程。';
  }

  @override
  String travelStorySubtitle(int places, int count) {
    return '$places 个地点 · $count 张照片和视频';
  }

  @override
  String get annualTogetherConsecutive => '每年差不多这个时候，这个人都会出现在你的照片里。';

  @override
  String get annualTogetherRepeated => '这些年，差不多这个时候，这个人多次出现在你的照片里。';

  @override
  String longTermEvolutionSpan(int span) {
    return '这些照片跨越了 $span 年。';
  }

  @override
  String longTermEvolutionMultipleYears(int count) {
    return '这个地方在你的相册里出现了 $count 个年份。';
  }

  @override
  String get detailAiPlaceholder => '正在整理这段记忆……';

  @override
  String get viewerLoadFailed => '无法加载图片';

  @override
  String get viewerRetry => '重试';

  @override
  String get viewerFavorite => '收藏';

  @override
  String get viewerShare => '分享';

  @override
  String get viewerInfo => '简介';

  @override
  String get viewerEdit => '编辑';

  @override
  String get viewerVideoPlay => '播放';

  @override
  String get viewerVideoPause => '暂停';

  @override
  String get viewerVideoMute => '静音';

  @override
  String get viewerVideoUnmute => '取消静音';

  @override
  String get viewerVideoUnavailable => '该视频暂时无法播放';

  @override
  String get infoTitle => '照片信息';

  @override
  String get infoDate => '日期';

  @override
  String get infoTime => '时间';

  @override
  String get infoLocation => '地点';

  @override
  String get infoType => '类型';

  @override
  String get infoSize => '尺寸';

  @override
  String get infoDuration => '时长';

  @override
  String get infoMemory => '所属记忆';

  @override
  String get infoTypePhoto => '照片';

  @override
  String get infoTypeVideo => '视频';

  @override
  String get infoTypeLivePhoto => 'Live Photo';

  @override
  String get livePhotoUnavailable => '暂时无法播放实况，松开后可再试';

  @override
  String get livePhotoHold => '按住播放实况';

  @override
  String get livePhotoPlay => '播放实况';

  @override
  String get livePhotoStop => '停止播放实况';

  @override
  String get editorCancel => '取消';

  @override
  String get editorDone => '完成';

  @override
  String get editorTabAdjust => '调整';

  @override
  String get editorTabFilter => '滤镜';

  @override
  String get editorTabCrop => '裁剪';

  @override
  String get editorExposure => '曝光';

  @override
  String get editorBrightness => '亮度';

  @override
  String get editorContrast => '对比度';

  @override
  String get editorHighlights => '高光';

  @override
  String get editorShadows => '阴影';

  @override
  String get editorSaturation => '饱和度';

  @override
  String get editorWarmth => '色温';

  @override
  String get editorFilterNone => '原片';

  @override
  String get editorFilterVivid => '鲜明';

  @override
  String get editorFilterWarm => '暖调';

  @override
  String get editorFilterCool => '冷调';

  @override
  String get editorFilterMono => '黑白';

  @override
  String get editorRotateLeft => '向左旋转';

  @override
  String get editorRotateRight => '向右旋转';

  @override
  String get editorStraighten => '拉直';

  @override
  String get editorAspectFree => '自由';

  @override
  String get editorAspectSquare => '方形';

  @override
  String get editorReset => '还原';

  @override
  String get dateClusterTitle => '这几天留下了很多照片。';

  @override
  String get samePlaceTitle => '这里有一段值得回看的记忆。';

  @override
  String yearRecapTitle(int year) {
    return '$year 年，有很多值得回看的片段。';
  }

  @override
  String get longTermEvolutionTitle => '这些照片记录了一段时间的变化。';

  @override
  String get annualTogetherTitle => '每年差不多这个时候，都有一组相似的记录。';

  @override
  String get samePlaceAcrossYearsTitle => '你已经连续几年来到这里。';

  @override
  String get navDiscover => '发现';

  @override
  String get navTimeline => '时光';

  @override
  String get navSearch => '搜索';

  @override
  String get discoverForYou => '今天，我想给你看这些。';

  @override
  String get discoverContinue => '继续回看';

  @override
  String get discoverStories => '这些故事，可能你还没注意过';

  @override
  String get discoverNoResults => '当前筛选下没有找到记忆。';

  @override
  String get sectionRecent => '最近发现';

  @override
  String get sectionPeople => '人物';

  @override
  String get sectionPlaces => '地点';

  @override
  String get sectionTrips => '旅途';

  @override
  String get sectionYears => '年份';

  @override
  String get sectionFirstMemories => '初见';

  @override
  String get sectionTogether => '每年相聚';

  @override
  String get sectionEvolution => '成长变化';

  @override
  String get memoryTypeRevisit => '故地重游';

  @override
  String get memoryTypeGathering => '聚会时光';

  @override
  String get filterPlacePrefix => '地点';

  @override
  String get filterPerson => '这个人';

  @override
  String get filterPhotos => '照片';

  @override
  String get filterVideos => '视频';

  @override
  String get filterFavorites => '收藏';

  @override
  String get filterClearAll => '清除全部';

  @override
  String get filterSheetTitle => '筛选';

  @override
  String get filterGroupTime => '时间';

  @override
  String get filterGroupPlace => '地点';

  @override
  String get filterGroupMemory => '记忆类型';

  @override
  String get filterGroupMedia => '媒体';

  @override
  String get filterApply => '查看结果';

  @override
  String get sortRecommended => '推荐';

  @override
  String get sortNewest => '最新';

  @override
  String get sortOldest => '最早';

  @override
  String get sortMostPhotos => '照片最多';

  @override
  String get searchHint => '搜索年份、地点、故事…';

  @override
  String get searchFilters => '高级筛选';

  @override
  String get searchNoResults => '没有匹配的记忆，换个词试试。';

  @override
  String get timelineEmpty => '整理完成后，你的时间线会出现在这里。';

  @override
  String timelineMonth(int month) {
    return '$month 月';
  }

  @override
  String placeAssetCount(int count) {
    return '$count 张照片和视频';
  }

  @override
  String get personNeutralLabel => '这个人';

  @override
  String personPhotoCount(int count) {
    return '$count 张照片和视频';
  }
}
