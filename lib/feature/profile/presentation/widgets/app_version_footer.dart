import 'package:flutter/material.dart';

import '../../../../core/index.dart';

class AppVersionFooter extends StatelessWidget {
  const AppVersionFooter({super.key});

  static const double _iconSize = 44;

  void _showAbout(BuildContext context, AppInfo info) {
    showAboutDialog(
      context: context,
      applicationName: AppConstants.appName,
      applicationVersion: 'Version ${info.versionWithBuild}',
      applicationIcon: const _AppIcon(size: 36),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final info = locator<AppInfo>();
    return Center(
      child: InkWell(
        onTap: () => _showAbout(context, info),
        borderRadius: BorderRadius.circular(AppConstants.radius + 4),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppConstants.spacingLg,
            vertical: AppConstants.spacingMd,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _AppIcon(size: _iconSize),
              const SizedBox(height: AppConstants.spacingSm + 2),
              Text(
                AppConstants.appName,
                style: context.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Version ${info.versionWithBuild}',
                style: context.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppIcon extends StatelessWidget {
  const _AppIcon({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.22),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Image.asset(
        AppAssets.appIcon,
        fit: BoxFit.cover,
        // The source is 1024²; decode at display size, not full size.
        cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
        // An asset that fails to decode is a build problem, not a runtime one,
        // but a blank tile beats a red error box on the Profile screen.
        errorBuilder: (_, _, _) => Icon(
          Icons.school_rounded,
          size: size * 0.55,
          color: colors.primary,
        ),
      ),
    );
  }
}
