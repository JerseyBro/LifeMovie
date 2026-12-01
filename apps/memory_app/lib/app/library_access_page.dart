import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:media_library/media_library.dart';
import 'package:memory_app/l10n/app_localizations.dart';

class LibraryAccessCheck extends StatelessWidget {
  const LibraryAccessCheck({super.key});

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class LibraryOnboarding extends StatelessWidget {
  const LibraryOnboarding({
    super.key,
    required this.permission,
    required this.onStart,
  });

  final MediaPermissionStatus permission;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final denied =
        permission == MediaPermissionStatus.denied ||
        permission == MediaPermissionStatus.restricted;
    return _LibraryAccessLayout(
      children: [
        const Spacer(),
        const Icon(Icons.photo_outlined, size: 42, color: AppColor.accent),
        const SizedBox(height: AppSpacing.large),
        Text(
          l10n.onboardingTitle,
          style: Theme.of(context).textTheme.displaySmall,
        ),
        const SizedBox(height: AppSpacing.medium),
        Text(
          l10n.onboardingSubtitle,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: AppSpacing.medium),
        Text(
          l10n.limitedPermissionHint,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const Spacer(),
        if (denied) ...[
          Text(l10n.permissionUnavailable),
          const SizedBox(height: AppSpacing.medium),
        ],
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: onStart,
            child: Text(
              permission == MediaPermissionStatus.notDetermined
                  ? l10n.onboardingCta
                  : l10n.onboardingRetry,
            ),
          ),
        ),
      ],
    );
  }
}

class LibraryIndexingPage extends StatelessWidget {
  const LibraryIndexingPage({super.key, required this.progress});

  final IndexProgress? progress;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final count = progress?.indexed ?? progress?.scanned ?? 0;
    return _LibraryAccessLayout(
      children: [
        const Spacer(),
        Text(
          l10n.indexingTitle,
          style: Theme.of(context).textTheme.displaySmall,
        ),
        const SizedBox(height: AppSpacing.medium),
        Text(
          l10n.indexingCount(count),
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: AppSpacing.large),
        const LinearProgressIndicator(),
        const Spacer(),
      ],
    );
  }
}

class _LibraryAccessLayout extends StatelessWidget {
  const _LibraryAccessLayout({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.all(AppSpacing.large),
            sliver: SliverFillRemaining(
              hasScrollBody: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: children,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
