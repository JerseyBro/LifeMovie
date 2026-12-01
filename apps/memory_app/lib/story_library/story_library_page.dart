import 'package:flutter/material.dart';
import 'package:memory_app/l10n/app_localizations.dart';
import 'package:memory_app/presentation/memory_candidate_copy_mapper.dart';
import 'package:memory_app/story_library/story_library.dart';
import 'package:memory_domain/memory_domain.dart';

class StoryLibraryActions extends StatefulWidget {
  const StoryLibraryActions({
    super.key,
    required this.library,
    required this.candidate,
    required this.onHidden,
  });

  final StoryLibrary library;
  final MemoryCandidate candidate;
  final VoidCallback onHidden;

  @override
  State<StoryLibraryActions> createState() => _StoryLibraryActionsState();
}

class _StoryLibraryActionsState extends State<StoryLibraryActions> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: widget.library,
      builder: (context, _) {
        final saved = widget.library.isSaved(widget.candidate);
        return Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _apply(hide: false),
              icon: Icon(saved ? Icons.bookmark : Icons.bookmark_border),
              label: Text(
                saved ? l10n.storyLibraryUnsave : l10n.storyLibrarySave,
              ),
            ),
            TextButton.icon(
              onPressed: _busy ? null : () => _apply(hide: true),
              icon: const Icon(Icons.visibility_off_outlined),
              label: Text(l10n.storyLibraryHide),
            ),
          ],
        );
      },
    );
  }

  Future<void> _apply({required bool hide}) async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    final library = widget.library;
    final story = widget.candidate;
    setState(() => _busy = true);
    try {
      if (hide) {
        final undo = await library.hideWithUndo(story);
        if (!mounted) return;
        widget.onHidden();
        if (!messenger.mounted) return;
        messenger.removeCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            content: Text(l10n.storyLibraryHiddenNotice),
            action: SnackBarAction(
              label: l10n.storyLibraryUndo,
              onPressed: () async {
                try {
                  await undo();
                } on Object {
                  if (messenger.mounted) {
                    messenger.showSnackBar(
                      SnackBar(content: Text(l10n.storyLibraryWriteFailed)),
                    );
                  }
                }
              },
            ),
          ),
        );
      } else {
        await library.setSaved(story, !library.isSaved(story));
      }
    } on Object {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.storyLibraryWriteFailed)),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

class StoryLibraryPage extends StatelessWidget {
  const StoryLibraryPage({
    super.key,
    required this.library,
    required this.onOpen,
  });

  final StoryLibrary library;
  final ValueChanged<MemoryCandidate> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.storyLibraryTitle),
          bottom: TabBar(
            tabs: [
              Tab(text: l10n.storyLibrarySaved),
              Tab(text: l10n.storyLibraryHidden),
            ],
          ),
        ),
        body: ListenableBuilder(
          listenable: library,
          builder: (context, _) => TabBarView(
            children: [
              _list(context, hidden: false),
              _list(context, hidden: true),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list(BuildContext context, {required bool hidden}) {
    final l10n = AppLocalizations.of(context)!;
    final items = hidden ? library.hiddenCandidates : library.savedCandidates;
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
            hidden ? l10n.storyLibraryEmptyHidden : l10n.storyLibraryEmptySaved,
          ),
        ),
      );
    }
    return ListView.builder(
      itemCount: items.length,
      itemBuilder: (context, index) {
        final story = items[index];
        final copy = const MemoryCandidateCopyMapper().map(story, l10n);
        return ListTile(
          title: Text(copy.title),
          subtitle: Text(copy.subtitle),
          onTap: hidden ? null : () => onOpen(story),
          trailing: hidden
              ? TextButton(
                  onPressed: () => _restore(context, story),
                  child: Text(l10n.storyLibraryRestore),
                )
              : const Icon(Icons.chevron_right),
        );
      },
    );
  }

  Future<void> _restore(BuildContext context, MemoryCandidate story) async {
    try {
      await library.setHidden(story, false);
    } on Object {
      if (!context.mounted) return;
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.storyLibraryWriteFailed)));
    }
  }
}
