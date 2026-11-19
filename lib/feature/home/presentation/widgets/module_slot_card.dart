import 'package:flutter/material.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../../home/models/index.dart';
import '../../../webview/presentation/screens/video_player_screen.dart';

/// How each slot type is dressed. One place, so the card and the player's tab
/// chip can't drift into naming the same module two different things.
extension ModuleTypeVisuals on ModuleType {
  IconData get icon => switch (this) {
    ModuleType.regular => Icons.play_circle_outline_rounded,
    ModuleType.offer => Icons.local_offer_rounded,
    ModuleType.payment => Icons.payments_rounded,
    ModuleType.notification => Icons.campaign_rounded,
    ModuleType.ad => Icons.storefront_rounded,
    ModuleType.unknown => Icons.info_outline_rounded,
  };

  /// Commercial cards carry the brand; an announcement is information, not a
  /// pitch, so it stays neutral rather than shouting in pink.
  Color tint(BuildContext context) => switch (this) {
    ModuleType.notification ||
    ModuleType.unknown => context.colors.onSurfaceVariant,
    _ => context.colors.primary,
  };
}

/// A non-class module — `offer`, `payment`, `notification` or `ad` — rendered
/// from the one `offerData` shape they share.
///
/// The **type** picks the tag, the glyph and the tint; the **layout** inside
/// `offerData` picks the body:
///
/// * `cta` → artwork + one button, which opens `ctaUrl` (or, on a `payment`
///   card, the in-app checkout — see [onPay]).
/// * `choices` → artwork + selectable options. Only an `offer` accepts a
///   response, so on any other type the options are read-only copy.
/// * `info` → artwork + copy, no controls. An `offer` still gets a way to say
///   yes, since an offer nobody can answer is a dead card.
///
/// A **locked** slot card arrives with `offerData: null` — the server blanks
/// it rather than sending content the student hasn't earned — so the card
/// falls back to its title and description behind a lock note.
class ModuleSlotCard extends StatefulWidget {
  const ModuleSlotCard({
    super.key,
    required this.module,
    this.onRespond,
    this.onPay,
  });

  final CourseModuleModel module;

  /// Posts the student's response, optionally naming the picked choice.
  /// Returns the failure, or null on success.
  ///
  /// Optional: only an `offer` has anything to respond to
  /// ([ModuleType.acceptsResponse]), so a read-only card — a notice pinned in
  /// the course player — omits it rather than passing a callback that can
  /// never fire.
  final Future<Failure?> Function(String? choiceId)? onRespond;

  /// Opens the app's own checkout. Given wherever a purchase can actually
  /// happen in place (the course player); without it a `payment` card falls
  /// back to whatever link the admin put on it.
  final VoidCallback? onPay;

  @override
  State<ModuleSlotCard> createState() => _ModuleSlotCardState();
}

class _ModuleSlotCardState extends State<ModuleSlotCard> {
  bool _sending = false;

  /// The option picked in this session. The module payload only says *whether*
  /// the student answered, never with what, so this is the only way the card
  /// can show the choice back to them right after they make it.
  String? _picked;

  CourseModuleModel get _module => widget.module;

  bool get _responded => _picked != null || (_module.hasResponded ?? false);

  Future<void> _respond({String? choiceId}) async {
    final respond = widget.onRespond;
    // Every path here is already behind `acceptsResponse`; this is the
    // belt-and-braces for a card given no responder.
    if (respond == null) return;
    setState(() => _sending = true);
    final failure = await respond(choiceId);
    if (!mounted) return;
    setState(() {
      _sending = false;
      if (failure == null) _picked = choiceId;
    });
    context.showSnackBar(
      failure?.message ?? "You're in — we'll be in touch about this.",
      isError: failure != null,
    );
  }

  Future<void> _openCta(String url) async {
    final opened = await openExternalUrl(url);
    if (!opened && mounted) {
      context.showSnackBar("Couldn't open this link", isError: true);
    }
  }

  /// [media] opening [link] on tap, or [media] as is when there's no link.
  Widget _tappableMedia(Widget media, {String? link}) {
    if (link == null) return media;
    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: () => _openCta(link), child: media),
    );
  }

  @override
  Widget build(BuildContext context) {
    final module = _module;
    final tint = module.type.tint(context);
    final data = module.offerData;
    final description = module.description?.trim();

    return Container(
      margin: const EdgeInsets.only(bottom: AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(AppConstants.radius + 4),
        border: Border.all(color: tint.withValues(alpha: 0.25)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (data != null && (data.hasVideo || data.hasImage))
            _tappableMedia(
              _SlotMedia(data: data, title: module.title),
              // A video thumbnail plays on tap; only a still image opens the
              // card's link.
              link: data.hasVideo ? null : data.linkFor(module.type),
            ),
          Padding(
            padding: const EdgeInsets.all(AppConstants.spacingMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _TypeTag(type: module.type, tint: tint),
                const SizedBox(height: AppConstants.spacingXs),
                Text(
                  module.title,
                  style: context.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    height: 1.3,
                  ),
                ),
                if (description != null && description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    stripHtml(description),
                    style: context.textTheme.bodySmall?.copyWith(
                      color: context.colors.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
                _SlotBody(state: this),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Everything below the copy: the choices, the button, or nothing at all.
class _SlotBody extends StatelessWidget {
  const _SlotBody({required this.state});

  final _ModuleSlotCardState state;

  @override
  Widget build(BuildContext context) {
    final module = state._module;
    final data = module.offerData;

    // Locked: the server sent no card content, so say why instead of drawing
    // an empty panel where the pitch should be.
    if (data == null) {
      if (module.isLocked) {
        return const _Gap(child: _LockedNote());
      }
      return const SizedBox.shrink();
    }

    // A paywall card is only worth its space if it can take money. That beats
    // the layout: an admin who marks a module `payment` has said what it's
    // for, whatever they picked in the layout dropdown.
    if (module.isPaymentSlot) {
      final pay = state.widget.onPay;
      final link = data.ctaLink;
      if (pay != null) {
        return _Gap(
          child: _SlotButton(label: 'Unlock', onPressed: pay),
        );
      }
      if (link != null) {
        return _Gap(
          child: _SlotButton(
            label: 'Continue',
            onPressed: () => state._openCta(link),
          ),
        );
      }
      return const SizedBox.shrink();
    }

    final choices = data.pickableChoices;
    if (choices.isNotEmpty && module.type.acceptsResponse) {
      return _Gap(
        child: _ChoiceList(state: state, choices: choices),
      );
    }

    final link = data.linkFor(module.type);
    if (link != null) {
      return _Gap(
        child: _SlotButton(
          label: module.type == ModuleType.ad ? 'Learn more' : 'Open',
          onPressed: () => state._openCta(link),
        ),
      );
    }

    // No link and nothing to pick. An offer still needs a way to say yes; an
    // announcement is finished as it is.
    if (module.type.acceptsResponse) {
      if (state._responded) return const _Gap(child: _RespondedRow());
      return _Gap(
        child: _SlotButton(
          label: "I'm interested",
          isLoading: state._sending,
          onPressed: state._sending ? null : () => state._respond(),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

/// Consistent breathing room between the copy and whatever acts on it.
class _Gap extends StatelessWidget {
  const _Gap({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppConstants.spacingMd),
    child: child,
  );
}

class _SlotButton extends StatelessWidget {
  const _SlotButton({
    required this.label,
    required this.onPressed,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;

  @override
  Widget build(BuildContext context) =>
      CustomButton(text: label, isLoading: isLoading, onPressed: onPressed);
}

/// The options on a `choices` card: one tap answers, so there's no separate
/// submit to hunt for. Once answered the list freezes — the API takes one
/// response per student and re-tapping would just fail.
class _ChoiceList extends StatelessWidget {
  const _ChoiceList({required this.state, required this.choices});

  final _ModuleSlotCardState state;
  final List<ModuleOfferChoice> choices;

  @override
  Widget build(BuildContext context) {
    final answered = state._responded;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, choice) in choices.indexed) ...[
          if (i > 0) const SizedBox(height: AppConstants.spacingSm),
          _ChoiceRow(
            choice: choice,
            picked: state._picked == choice.id,
            // Answered but not by this row, or a request in flight: readable,
            // not tappable.
            disabled: answered || state._sending,
            onTap: () => state._respond(choiceId: choice.id),
          ),
        ],
        if (answered) ...[
          const SizedBox(height: AppConstants.spacingSm),
          const _RespondedRow(),
        ],
      ],
    );
  }
}

class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    required this.choice,
    required this.picked,
    required this.disabled,
    required this.onTap,
  });

  final ModuleOfferChoice choice;
  final bool picked;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final success = AppColors.successColor(context);
    final description = choice.description?.trim();
    final foreground = picked
        ? colors.onSurface
        : disabled
        ? colors.onSurfaceVariant
        : colors.onSurface;
    return Material(
      color: picked ? success.withValues(alpha: 0.10) : colors.surface,
      borderRadius: BorderRadius.circular(AppConstants.radius),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppConstants.radius),
        onTap: disabled ? null : onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppConstants.spacingMd,
            vertical: AppConstants.spacingSm + 2,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppConstants.radius),
            border: Border.all(
              color: picked ? success : colors.outlineVariant,
              width: picked ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                picked
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_off_rounded,
                size: 20,
                color: picked ? success : colors.onSurfaceVariant,
              ),
              const SizedBox(width: AppConstants.spacingSm + 2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      choice.label,
                      style: context.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: foreground,
                      ),
                    ),
                    if (description != null && description.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        description,
                        style: context.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The small all-caps tag naming what kind of card this is.
class _TypeTag extends StatelessWidget {
  const _TypeTag({required this.type, required this.tint});

  final ModuleType type;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(type.icon, size: 13, color: tint),
        const SizedBox(width: 5),
        Text(
          type.badgeLabel,
          style: context.textTheme.labelSmall?.copyWith(
            color: tint,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),
      ],
    );
  }
}

class _LockedNote extends StatelessWidget {
  const _LockedNote();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: [
        Icon(
          Icons.lock_outline_rounded,
          size: 18,
          color: colors.onSurfaceVariant,
        ),
        const SizedBox(width: AppConstants.spacingSm),
        Expanded(
          child: Text(
            'Unlocks with your enrollment',
            style: context.textTheme.labelMedium?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _RespondedRow extends StatelessWidget {
  const _RespondedRow();

  @override
  Widget build(BuildContext context) {
    final success = AppColors.successColor(context);
    return Row(
      children: [
        Icon(Icons.check_circle_rounded, size: 18, color: success),
        const SizedBox(width: AppConstants.spacingSm),
        Text(
          'Response recorded',
          style: context.textTheme.labelLarge?.copyWith(
            color: success,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

/// The card's hero media.
///
/// Priority order:
///   1. `videoUrl` (YouTube or Drive) → tappable [VideoThumbnail]
///   2. `image` (any static URL)      → plain [AdaptiveImage]
///
/// Both keep the 16:9 aspect ratio so the card height is consistent.
class _SlotMedia extends StatelessWidget {
  const _SlotMedia({required this.data, required this.title});

  final ModuleOfferData data;
  final String title;

  @override
  Widget build(BuildContext context) {
    if (data.hasVideo) {
      return VideoThumbnail(url: data.videoUrl!, title: title);
    }
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: AdaptiveImage(imageUrl: data.image!, fit: BoxFit.cover),
    );
  }
}
