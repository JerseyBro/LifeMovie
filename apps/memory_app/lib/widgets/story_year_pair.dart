import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:media_library/media_library.dart';
import 'package:memory_app/l10n/app_localizations.dart';
import 'package:memory_app/media_viewer/photo_open_transition.dart';
import 'package:memory_app/widgets/media_preview.dart';
import 'package:memory_domain/memory_domain.dart';

class StoryYearPair extends StatelessWidget {
  const StoryYearPair({
    super.key,
    required this.assets,
    required this.repository,
    this.onOpen,
  });

  final List<MediaAsset> assets;
  final MediaRepository repository;
  final void Function(PhotoSourceKey source, int index)? onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < assets.length; i++) ...[
          if (i > 0) const SizedBox(width: 2),
          Expanded(
            child: Builder(
              builder: (tileContext) {
                final photo = Stack(
                  fit: StackFit.expand,
                  children: [
                    MediaPreview(
                      repository: repository,
                      assetId: assets[i].id,
                      size: onOpen == null
                          ? feedPreviewSize
                          : detailPreviewSize,
                      usePreview: onOpen != null,
                      borderRadius: 0,
                    ),
                    Positioned(
                      top: AppSpacing.small,
                      left: AppSpacing.small,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: .65),
                          borderRadius: BorderRadius.circular(AppRadius.button),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.small,
                            vertical: AppSpacing.xSmall,
                          ),
                          child: Text(
                            l10n.yearPairLabel(assets[i].creationDate!.year),
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
                final open = onOpen;
                if (open == null) return photo;
                final source = PhotoSourceKey(context, assets[i].id);
                return KeyedSubtree(
                  key: source,
                  child: InkWell(
                    key: ValueKey('year-pair-${assets[i].id}'),
                    onTap: () => open(source, i),
                    child: photo,
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}
