import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:memory_domain/memory_domain.dart';

/// Local choices for whole stories. Only candidates from the current scan may
/// be displayed. Saved/hidden records contain no title, photo or raw asset ID.
class StoryLibrary extends ChangeNotifier {
  StoryLibrary(File file) : _file = file;
  StoryLibrary.inMemory() : _file = null;

  final File? _file;
  Future<void> _pending = Future.value();
  bool _loaded = false;
  bool _disposed = false;
  List<_Choice> _choices = const [];
  Set<MemoryCandidate> _current = {};
  final Map<MemoryCandidate, _Choice> _matched = {};

  List<MemoryCandidate> get savedCandidates =>
      _matched.keys.where((c) => isSaved(c) && !isHidden(c)).toList();
  List<MemoryCandidate> get hiddenCandidates =>
      _matched.keys.where(isHidden).toList();
  bool isSaved(MemoryCandidate candidate) =>
      _matched[candidate]?.saved ?? false;
  bool isHidden(MemoryCandidate candidate) =>
      _matched[candidate]?.hidden ?? false;

  Future<void> load() => _enqueue(_read);

  void updateCandidates(List<MemoryCandidate> accessibleCandidates) {
    _current = accessibleCandidates.toSet();
    _resolve();
  }

  Future<void> setSaved(MemoryCandidate candidate, bool value) =>
      _change(candidate, saved: value);
  Future<void> setHidden(MemoryCandidate candidate, bool value) =>
      _change(candidate, hidden: value);

  /// The undo operation refers to this committed choice even if a rescan
  /// replaces the candidate while the snackbar is visible.
  Future<Future<void> Function()> hideWithUndo(
    MemoryCandidate candidate,
  ) async {
    final choice = await _change(candidate, hidden: true);
    return () => _enqueue(() async {
      if (choice == null || !_choices.contains(choice)) return;
      final next = [..._choices]..remove(choice);
      if (choice.saved) {
        next.add(
          _Choice(choice.subject, choice.anchors, saved: true, hidden: false),
        );
      }
      await _commit(next);
    });
  }

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final next = _pending.then((_) => action());
    _pending = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  Future<void> _read() async {
    if (_loaded) return;
    final file = _file;
    if (file != null) {
      try {
        final data = jsonDecode(await file.readAsString());
        if (data is! Map || data['version'] != 1 || data['choices'] is! List) {
          throw const FormatException('Unsupported story library');
        }
        _choices = (data['choices'] as List).map(_Choice.fromJson).toList();
      } on PathNotFoundException {
        _choices = const [];
      }
    }
    _loaded = true;
    _resolve();
  }

  Future<_Choice?> _change(MemoryCandidate c, {bool? saved, bool? hidden}) =>
      _enqueue(() async {
        await _read();
        if (!_current.contains(c) || c.mediaIds.isEmpty) {
          throw StateError('Story is no longer accessible');
        }
        final old = _matched[c];
        final nextSaved = saved ?? old?.saved ?? false;
        final nextHidden = hidden ?? old?.hidden ?? false;
        if (nextSaved == (old?.saved ?? false) &&
            nextHidden == (old?.hidden ?? false)) {
          return old;
        }
        final next = [..._choices]..remove(old);
        _Choice? changed;
        if (nextSaved || nextHidden) {
          changed = old == null
              ? _Choice.capture(c, saved: nextSaved, hidden: nextHidden)
              : _Choice(
                  old.subject,
                  old.anchors,
                  saved: nextSaved,
                  hidden: nextHidden,
                );
          next.add(changed);
        }
        await _commit(next);
        return changed;
      });

  Future<void> _commit(List<_Choice> next) async {
    final file = _file;
    if (file != null) {
      await file.parent.create(recursive: true);
      final temporary = File('${file.path}.tmp');
      await temporary.writeAsString(
        jsonEncode({'version': 1, 'choices': next}),
        flush: true,
      );
      await temporary.rename(file.path);
    }
    _choices = next;
    _resolve();
  }

  void _resolve() {
    _matched.clear();
    final bySubject = <String, List<_Choice>>{};
    for (final choice in _choices) {
      (bySubject[choice.subject] ??= []).add(choice);
    }
    final matches = <_Choice, List<MemoryCandidate>>{};
    final associations = <MemoryCandidate, int>{};
    final mediaHashes = <String, String>{};
    if (bySubject.isNotEmpty) {
      for (final candidate in _current) {
        final options = bySubject[_subject(candidate)];
        if (options == null || candidate.mediaIds.isEmpty) continue;
        final media = {
          for (final id in candidate.mediaIds)
            mediaHashes.putIfAbsent(id, () => _digest(id)),
        };
        for (final choice in options) {
          if (!choice.matches(media)) continue;
          (matches[choice] ??= []).add(candidate);
          associations.update(candidate, (n) => n + 1, ifAbsent: () => 1);
        }
      }
    }
    // A split or merge can produce competing matches. Never transfer a user's
    // choice to an arbitrary story; its original record remains recoverable.
    for (final match in matches.entries) {
      if (match.value.length == 1 && associations[match.value.single] == 1) {
        _matched[match.value.single] = match.key;
      }
    }
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

String _digest(String value) =>
    sha256.convert(utf8.encode('lifemovie-story-library-v1:$value')).toString();

String _subject(MemoryCandidate c) {
  final people = c.personIds.toSet().toList()..sort();
  return people.isEmpty
      ? c.type.name
      : '${c.type.name}/${_digest(jsonEncode(people))}';
}

class _Choice {
  _Choice(
    this.subject,
    this.anchors, {
    required this.saved,
    required this.hidden,
  });

  final String subject;
  final Set<String> anchors;
  final bool saved;
  final bool hidden;

  factory _Choice.capture(
    MemoryCandidate c, {
    required bool saved,
    required bool hidden,
  }) {
    // Cluster labels such as "P1" are assigned again on each scan. Use up to
    // twelve real asset references spread across the story's membership.
    final media = c.mediaIds.toSet().toList()..sort();
    final count = math.min(media.length, 12);
    final anchors = {
      for (var i = 0; i < count; i++)
        _digest(media[count == 1 ? 0 : i * (media.length - 1) ~/ (count - 1)]),
    };
    return _Choice(_subject(c), anchors, saved: saved, hidden: hidden);
  }

  bool matches(Set<String> media) {
    final hits = anchors.where(media.contains).length;
    if (anchors.length == 1) return hits == 1 && media.length == 1;
    return hits >= 2 && (hits * 2 > anchors.length || hits == media.length);
  }

  Map<String, Object?> toJson() => {
    'subject': subject,
    'anchors': anchors.toList(),
    'saved': saved,
    'hidden': hidden,
  };

  factory _Choice.fromJson(Object? value) {
    if (value is! Map ||
        value['subject'] is! String ||
        value['anchors'] is! List ||
        value['saved'] is! bool ||
        value['hidden'] is! bool) {
      throw const FormatException('Invalid story library entry');
    }
    final anchors = value['anchors'] as List;
    final digest = RegExp(r'^[0-9a-f]{64}$');
    if (anchors.isEmpty ||
        anchors.length > 12 ||
        !anchors.every((v) => v is String && digest.hasMatch(v))) {
      throw const FormatException('Invalid story references');
    }
    return _Choice(
      value['subject'] as String,
      anchors.cast<String>().toSet(),
      saved: value['saved'] as bool,
      hidden: value['hidden'] as bool,
    );
  }
}
