import 'package:flutter/foundation.dart';
import 'package:media_library/media_library.dart';
import 'package:memory_engine/memory_engine.dart';

/// Resolves city-level place labels for discovery place cards. Labels come
/// from the platform geocoder and are cached in memory; failures fall back
/// to a count-based neutral label so no section ever fakes data.
class PlaceLabelResolver extends ChangeNotifier {
  PlaceLabelResolver(this._repository);

  final MediaRepository _repository;
  // Cluster IDs can be reassigned after a library change. A summary belongs
  // to exactly one indexed snapshot; stale labels cannot match a new one.
  final _requests = Expando<Future<String>>();
  final _labels = Expando<String>();

  Future<String> labelFor(DiscoveryPlaceSummary place) =>
      _requests[place] ??= _resolve(place);

  /// Only search labels already requested by the discovery or filter UI.
  Map<String, String> knownLabels(Iterable<DiscoveryPlaceSummary> places) => {
    for (final place in places)
      if (_labels[place] case final String label) place.placeId: label,
  };

  Future<String> _resolve(DiscoveryPlaceSummary place) async {
    String? label;
    try {
      label = await _repository.loadPlaceLabel(place.center);
    } on Exception {
      // City labels can be unavailable offline.
    }
    final number = int.tryParse(place.placeId.replaceFirst('cluster-', ''));
    final fallback = number == null ? '地点' : '地点 ${number + 1}';
    final resolved = label == null || label.trim().isEmpty
        ? fallback
        : label.trim();
    _labels[place] = resolved;
    if (hasListeners) notifyListeners();
    return resolved;
  }
}
