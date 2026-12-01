import 'package:memory_domain/memory_domain.dart';

/// The first and last dated photos in a same-place story's accessible media.
List<MediaAsset> selectYearPair(
  MemoryCandidateType type,
  Iterable<MediaAsset> storyAssets,
) {
  if (type != MemoryCandidateType.samePlaceAcrossYears) return const [];
  MediaAsset? first;
  MediaAsset? last;
  for (final asset in storyAssets) {
    final date = asset.creationDate;
    if (date == null ||
        (asset.type != MediaType.image && asset.type != MediaType.livePhoto)) {
      continue;
    }
    if (first == null || date.isBefore(first.creationDate!)) first = asset;
    if (last == null || date.isAfter(last.creationDate!)) last = asset;
  }
  if (first == null ||
      last == null ||
      first.creationDate!.year == last.creationDate!.year) {
    return const [];
  }
  return [first, last];
}
