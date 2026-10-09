import 'package:course_fisher/core/index.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// A third-party sign-in provider: its brand mark plus whether that mark is
/// monochrome (and should adopt the current text colour) or full-colour.
enum SocialProvider {
  google(AppAssets.googleLogo, monochrome: false, label: 'Google'),
  apple(AppAssets.appleLogo, monochrome: true, label: 'Apple');

  // Facebook sign-in is disabled for now — re-enable by uncommenting.
  // facebook(AppAssets.facebookLogo, monochrome: false, label: 'Facebook');

  const SocialProvider(
    this.asset, {
    required this.monochrome,
    required this.label,
  });

  final String asset;
  final bool monochrome;
  final String label;

  static SocialProvider? fromName(String? name) {
    for (final provider in values) {
      if (provider.name == name) return provider;
    }
    return null;
  }
}

/// A centred row of compact, equally-weighted social sign-in buttons.
///
/// Icon-only by design: at this size the brand marks alone read cleaner than
/// logo + text, and keep the row calm next to the primary call-to-action.
class SocialSignInRow extends StatelessWidget {
  const SocialSignInRow({
    super.key,
    required this.onSelected,
    this.providers,
    this.loadingProvider,
  });

  final ValueChanged<SocialProvider> onSelected;
  final SocialProvider? loadingProvider;

  /// Providers to show. Defaults to a platform-aware set: Google everywhere,
  /// Apple only on Apple platforms (iOS/macOS), where its guidelines require it.
  final List<SocialProvider>? providers;

  static List<SocialProvider> get _defaultProviders {
    final isApplePlatform =
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
    return [SocialProvider.google, if (isApplePlatform) SocialProvider.apple];
  }

  @override
  Widget build(BuildContext context) {
    final providers = this.providers ?? _defaultProviders;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final provider in providers) ...[
          _SocialTile(
            provider: provider,
            isLoading: provider == loadingProvider,
            onPressed: () => onSelected(provider),
          ),
          if (provider != providers.last) SizedBox(width: 14.w),
        ],
      ],
    );
  }
}

class _SocialTile extends StatelessWidget {
  const _SocialTile({
    required this.provider,
    required this.onPressed,
    this.isLoading = false,
  });

  final SocialProvider provider;
  final VoidCallback onPressed;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Semantics(
      button: true,
      enabled: !isLoading,
      label: isLoading
          ? 'Signing in with ${provider.label}'
          : 'Continue with ${provider.label}',
      child: InkResponse(
        onTap: isLoading ? null : onPressed,
        radius: 28.w,
        child: Padding(
          padding: EdgeInsets.all(16.w),
          // Same 24.w box either way, so the row doesn't reflow mid-sign-in.
          child: SizedBox(
            height: 24.w,
            width: 24.w,
            child: isLoading
                ? Center(
                    child: SizedBox(
                      height: 20.w,
                      width: 20.w,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: colors.onSurface,
                      ),
                    ),
                  )
                : AdaptiveImage(
                    imageUrl: provider.asset,
                    height: 24.w,
                    width: 24.w,
                    fit: BoxFit.contain,
                    color: provider.monochrome ? colors.onSurface : null,
                  ),
          ),
        ),
      ),
    );
  }
}
