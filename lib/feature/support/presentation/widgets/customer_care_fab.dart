import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../config/theme/index.dart';
import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';

/// The floating customer-care button every [BaseScaffoldWrapper] screen
/// carries. Tapping it opens [CustomerCareSheet], which lists the contacts the
/// admin set up under *Settings → Customer care* (`GET /customer-care`).
class CustomerCareFab extends StatefulWidget {
  const CustomerCareFab({super.key});

  @override
  State<CustomerCareFab> createState() => _CustomerCareFabState();
}

class _CustomerCareFabState extends State<CustomerCareFab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  late final Animation<double> _scale = Tween<double>(
    begin: 1.0,
    end: 1.08,
  ).animate(CurvedAnimation(parent: _pulse, curve: Curves.easeInOut));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A button that breathes forever is exactly what reduce-motion asks to
    // stop.
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse
        ..stop()
        ..value = 0;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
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
      child: Semantics(
        button: true,
        label: 'Customer care',
        child: GestureDetector(
          onTap: () {
            HapticFeedback.mediumImpact();
            CustomerCareSheet.show(context);
          },
          child: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: _brandGradient(colors),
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
            child: Icon(
              Icons.headset_mic_rounded,
              color: colors.onPrimary,
              size: 24,
            ),
          ),
        ),
      ),
    );
  }
}

LinearGradient _brandGradient(ColorScheme colors) => LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [
    colors.primary,
    Color.alphaBlend(Colors.black.withValues(alpha: 0.18), colors.primary),
  ],
);

/// The contacts sheet. Drawn from the app-wide [CustomerCareCubit], so the
/// first open fetches and every later one opens on the cached list (re-checked
/// in the background once it goes stale).
class CustomerCareSheet extends StatelessWidget {
  const CustomerCareSheet({super.key});

  static Future<void> show(BuildContext context) {
    final cubit = locator<CustomerCareCubit>();
    unawaited(cubit.ensureLoaded());
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.colors.surface,
      builder: (_) => BlocProvider<CustomerCareCubit>.value(
        value: cubit,
        child: const KeyboardAwareSheet(
          maxHeightFactor: 0.85,
          child: CustomerCareSheet(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // No drag handle here: the theme's `showDragHandle: true` already
        // draws one above this content.
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppConstants.spacingLg,
            AppConstants.spacingSm,
            AppConstants.spacingLg,
            AppConstants.spacingLg,
          ),
          child: FadeSlideIn(
            child: Column(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: _brandGradient(colors),
                    boxShadow: [
                      BoxShadow(
                        color: colors.primary.withValues(alpha: 0.3),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.headset_mic_rounded,
                    color: colors.onPrimary,
                    size: 26,
                  ),
                ),
                const SizedBox(height: AppConstants.spacingMd),
                Text(
                  'Customer care',
                  style: context.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: AppConstants.spacingXs),
                Text(
                  "We're here to help you",
                  style: context.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              AppConstants.spacingLg,
              0,
              AppConstants.spacingLg,
              AppConstants.spacingLg + context.sheetBottomInset,
            ),
            child: BlocBuilder<CustomerCareCubit, CustomerCareState>(
              builder: (context, state) => AnimatedContentSwitcher(
                child: switch (state.status) {
                  CustomerCareStatus.initial || CustomerCareStatus.loading =>
                    const _ContactsSkeleton(key: ValueKey('loading')),
                  CustomerCareStatus.failure => SectionErrorView(
                    key: const ValueKey('failure'),
                    failure: state.failure!,
                    onRetry: context.read<CustomerCareCubit>().load,
                  ),
                  CustomerCareStatus.success when state.contacts.isEmpty =>
                    const PremiumEmptyView(
                      key: ValueKey('empty'),
                      icon: Icons.support_agent_rounded,
                      title: 'No contacts yet',
                      message:
                          'Support contacts will appear here once they are '
                          'set up.',
                    ),
                  CustomerCareStatus.success => Column(
                    key: const ValueKey('contacts'),
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // In the order received: it is the admin's display
                      // order.
                      for (final (i, contact) in state.contacts.indexed) ...[
                        if (i > 0)
                          const SizedBox(height: AppConstants.spacingSm),
                        _ContactTile(contact: contact),
                      ],
                    ],
                  ),
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One contact. Tapping opens it (dialler, mail, WhatsApp, a web page); when
/// there's nothing to open — or the device can't open it — the value is copied
/// instead and the tile says so in place, since a snackbar would land behind
/// the sheet. Long-press always copies.
class _ContactTile extends StatefulWidget {
  const _ContactTile({required this.contact});

  final CustomerCareContactModel contact;

  @override
  State<_ContactTile> createState() => _ContactTileState();
}

class _ContactTileState extends State<_ContactTile> {
  bool _copied = false;
  Timer? _copiedTimer;

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  Future<void> _open() async {
    final uri = widget.contact.launchUri;
    if (uri == null) {
      _copy();
      return;
    }
    HapticFeedback.selectionClick();
    var opened = false;
    try {
      opened = await launchUrl(
        uri,
        mode: widget.contact.opensInBrowser
            ? LaunchMode.externalApplication
            : LaunchMode.platformDefault,
      );
    } catch (e, s) {
      AppLogger.e(
        'Customer care: could not open $uri',
        error: e,
        stackTrace: s,
      );
    }
    if (!mounted) return;
    if (opened) {
      Navigator.of(context).maybePop();
    } else {
      _copy();
    }
  }

  void _copy() {
    final value = widget.contact.value;
    if (value.isEmpty) return;
    HapticFeedback.lightImpact();
    Clipboard.setData(ClipboardData(text: value));
    setState(() => _copied = true);
    _copiedTimer?.cancel();
    _copiedTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final contact = widget.contact;
    final colors = context.colors;
    final canOpen = contact.launchUri != null;
    final radius = BorderRadius.circular(AppConstants.radius * 2);
    final meta = context.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    return Material(
      color: colors.surface,
      borderRadius: radius,
      child: InkWell(
        onTap: _open,
        onLongPress: _copy,
        borderRadius: radius,
        child: Container(
          padding: const EdgeInsets.all(AppConstants.spacingMd),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _iconFor(contact.channel, canOpen: canOpen),
                  size: 22,
                  color: colors.primary,
                ),
              ),
              const SizedBox(width: AppConstants.spacingMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      contact.label.isNotEmpty
                          ? contact.label
                          : _channelName(contact.channel),
                      style: context.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (contact.value.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        contact.value,
                        style: context.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface,
                        ),
                      ),
                    ],
                    if (contact.description != null) ...[
                      const SizedBox(height: AppConstants.spacingXs),
                      Text(contact.description!, style: meta),
                    ],
                    if (contact.availableHours != null) ...[
                      const SizedBox(height: AppConstants.spacingXs),
                      Row(
                        children: [
                          Icon(
                            Icons.schedule_rounded,
                            size: 14,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: AppConstants.spacingXs),
                          Expanded(
                            child: Text(contact.availableHours!, style: meta),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppConstants.spacingSm),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: _copied
                    ? Text(
                        'Copied',
                        key: const ValueKey('copied'),
                        style: context.textTheme.labelSmall?.copyWith(
                          color: AppColors.successColor(context),
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    : Icon(
                        canOpen
                            ? Icons.arrow_forward_ios_rounded
                            : Icons.copy_rounded,
                        key: ValueKey(canOpen),
                        size: canOpen ? 14 : 18,
                        color: colors.onSurfaceVariant,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static IconData _iconFor(
    CustomerCareChannel channel, {
    required bool canOpen,
  }) => switch (channel) {
    CustomerCareChannel.phone => Icons.phone_in_talk_rounded,
    CustomerCareChannel.email => Icons.mail_outline_rounded,
    CustomerCareChannel.whatsapp => Icons.chat_rounded,
    CustomerCareChannel.viber => Icons.call_rounded,
    CustomerCareChannel.messenger => Icons.messenger_outline_rounded,
    CustomerCareChannel.telegram => Icons.send_rounded,
    CustomerCareChannel.other =>
      canOpen ? Icons.link_rounded : Icons.info_outline_rounded,
  };

  static String _channelName(CustomerCareChannel channel) => switch (channel) {
    CustomerCareChannel.phone => 'Phone',
    CustomerCareChannel.email => 'Email',
    CustomerCareChannel.whatsapp => 'WhatsApp',
    CustomerCareChannel.viber => 'Viber',
    CustomerCareChannel.messenger => 'Messenger',
    CustomerCareChannel.telegram => 'Telegram',
    CustomerCareChannel.other => 'Contact',
  };
}

/// Two placeholder tiles shaped like [_ContactTile], so the swap to the real
/// list doesn't jump.
class _ContactsSkeleton extends StatelessWidget {
  const _ContactsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppConstants.radius * 2);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ShimmerBox(height: 76, borderRadius: radius),
        const SizedBox(height: AppConstants.spacingSm),
        ShimmerBox(height: 76, borderRadius: radius),
      ],
    );
  }
}
