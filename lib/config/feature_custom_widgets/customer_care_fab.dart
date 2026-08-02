import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/index.dart';

const _kPhoneNumber = '9861100736';

/// Premium floating customer-care button with a gradient background, soft glow
/// shadow, and a frosted-glass bottom sheet.
class CustomerCareFab extends StatefulWidget {
  const CustomerCareFab({super.key});

  @override
  State<CustomerCareFab> createState() => _CustomerCareFabState();
}

class _CustomerCareFabState extends State<CustomerCareFab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);
    _scale = Tween<double>(
      begin: 1.0,
      end: 1.08,
    ).animate(CurvedAnimation(parent: _pulse, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ScaleTransition(
      scale: _scale,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.mediumImpact();
          _showCareSheet(context);
        },
        child: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                colors.primary,
                Color.alphaBlend(
                  Colors.black.withValues(alpha: 0.18),
                  colors.primary,
                ),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: colors.primary.withValues(alpha: 0.45),
                blurRadius: 20,
                spreadRadius: 2,
                offset: const Offset(0, 6),
              ),
              BoxShadow(
                color: colors.primary.withValues(alpha: 0.20),
                blurRadius: 36,
                spreadRadius: 6,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: const Icon(
            Icons.headset_mic_rounded,
            color: Colors.white,
            size: 24,
          ),
        ),
      ),
    );
  }

  static Future<void> _launchPhone() async {
    final uri = Uri.parse('tel:$_kPhoneNumber');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  static Future<void> _launchWhatsApp() async {
    final uri = Uri.parse('https://wa.me/$_kPhoneNumber');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  static void _showCareSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      isScrollControlled: true,
      builder: (ctx) => _CareSheet(
        bottomNavBarPadding: 10,
        onCall: () {
          Navigator.of(ctx).pop();
          _launchPhone();
        },
        onWhatsApp: () {
          Navigator.of(ctx).pop();
          _launchWhatsApp();
        },
      ),
    );
  }
}

// ── Premium frosted-glass bottom sheet ───────────────────────────────────────

class _CareSheet extends StatelessWidget {
  const _CareSheet({
    required this.bottomNavBarPadding,
    required this.onCall,
    required this.onWhatsApp,
  });

  final double bottomNavBarPadding;
  final VoidCallback onCall;
  final VoidCallback onWhatsApp;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.only(
          left: AppConstants.spacingLg,
          right: AppConstants.spacingLg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: AppConstants.spacingMd),
            // Drag handle
            Container(
              height: 4,
              width: 40,
              decoration: BoxDecoration(
                color: colors.onSurfaceVariant.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: AppConstants.spacingLg),
            // Icon + title
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    colors.primary,
                    Color.alphaBlend(
                      Colors.black.withValues(alpha: 0.18),
                      colors.primary,
                    ),
                  ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: colors.primary.withValues(alpha: 0.3),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: const Icon(
                Icons.headset_mic_rounded,
                color: Colors.white,
                size: 26,
              ),
            ),
            const SizedBox(height: AppConstants.spacingMd),
            Text(
              'Customer Care',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'We\'re here to help you',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppConstants.spacingLg),
            _CareTile(
              icon: Icons.phone_in_talk_rounded,
              label: 'Call us',
              subtitle: _kPhoneNumber,
              gradient: [const Color(0xFF4CAF50), const Color(0xFF2E7D32)],
              onTap: onCall,
            ),
            const SizedBox(height: AppConstants.spacingMd),
            _CareTile(
              icon: Icons.chat_rounded,
              label: 'WhatsApp',
              subtitle: _kPhoneNumber,
              gradient: [const Color(0xFF25D366), const Color(0xFF128C7E)],
              onTap: onWhatsApp,
            ),
            const SizedBox(height: AppConstants.spacingMd),
            // Bottom clearance: system safe-area + floating nav pill height so
            // the last tile never sits flush against the navigation bar.
            SizedBox(
              height:
                  bottomInset +
                  MediaQuery.of(context).padding.bottom +
                  bottomNavBarPadding,
            ),
          ],
        ),
      ),
    );
  }
}

class _CareTile extends StatelessWidget {
  const _CareTile({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.gradient,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final List<Color> gradient;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppConstants.spacingMd,
            vertical: 14,
          ),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: colors.outlineVariant.withValues(alpha: 0.5),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: gradient,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: gradient.first.withValues(alpha: 0.4),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Icon(icon, color: Colors.white, size: 22),
              ),
              const SizedBox(width: AppConstants.spacingMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: context.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHigh,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.arrow_forward_ios_rounded,
                  color: colors.onSurfaceVariant,
                  size: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
