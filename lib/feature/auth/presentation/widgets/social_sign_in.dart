import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:linking_dreams/core/index.dart';

/// A third-party sign-in provider: its brand mark plus whether that mark is
/// monochrome (and should adopt the current text colour) or full-colour.
enum SocialProvider {
  google(AppAssets.googleLogo, monochrome: false, label: 'Google'),
  apple(AppAssets.appleLogo, monochrome: true, label: 'Apple'),
  facebook(AppAssets.facebookLogo, monochrome: false, label: 'Facebook');

  const SocialProvider(this.asset, {required this.monochrome, required this.label});

  final String asset;
  final bool monochrome;
  final String label;
}

/// A centred row of compact, equally-weighted social sign-in buttons.
///
/// Icon-only by design: at this size the brand marks alone read cleaner than
/// logo + text, and keep the row calm next to the primary call-to-action.
class SocialSignInRow extends StatelessWidget {
  const SocialSignInRow({
    super.key,
    required this.onSelected,
    this.providers = SocialProvider.values,
  });

  final ValueChanged<SocialProvider> onSelected;
  final List<SocialProvider> providers;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final provider in providers) ...[
          _SocialTile(
            provider: provider,
            onPressed: () => onSelected(provider),
          ),
          if (provider != providers.last) SizedBox(width: 14.w),
        ],
      ],
    );
  }
}

class _SocialTile extends StatelessWidget {
  const _SocialTile({required this.provider, required this.onPressed});

  final SocialProvider provider;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(16.r);

    return Semantics(
      button: true,
      label: 'Continue with ${provider.label}',
      child: Material(
        color: colors.surface,
        borderRadius: radius,
        child: InkWell(
          onTap: onPressed,
          borderRadius: radius,
          child: Ink(
            height: 56.w,
            width: 72.w,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Center(
              child: SvgPicture.asset(
                provider.asset,
                height: 24.w,
                width: 24.w,
                colorFilter: provider.monochrome
                    ? ColorFilter.mode(colors.onSurface, BlendMode.srcIn)
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
