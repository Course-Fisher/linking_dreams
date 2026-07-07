import 'package:flutter/material.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';

class HomeDashboardView extends StatelessWidget {
  const HomeDashboardView({super.key, required this.data});

  final HomeData data;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: AppConstants.spacingXl),
      children: [
        const SizedBox(height: AppConstants.spacingMd),
        _HeroCard(data: data),
        const SizedBox(height: AppConstants.spacingLg),
        _StatRow(stats: data.stats),
        const SizedBox(height: AppConstants.spacingLg),
        const _SectionTitle('Colour roles'),
        const SizedBox(height: AppConstants.spacingSm),
        const _PaletteGrid(),
        const SizedBox(height: AppConstants.spacingLg),
        const _SectionTitle('Components'),
        const SizedBox(height: AppConstants.spacingSm),
        const _ComponentsCard(),
      ],
    );
  }
}

/// Full-bleed hero using BOTH brand colours: a pink → black gradient with
/// white (onPrimary) content and a translucent chip.
class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.data});

  final HomeData data;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // A deeper shade of the brand pink (kept in-hue via HSL) — friendlier than
    // fading to black, which reads too heavy for an LMS hero.
    final heroDeep = HSLColor.fromColor(
      colors.primary,
    ).withLightness(0.30).toColor();
    return Container(
      padding: const EdgeInsets.all(AppConstants.spacingLg),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colors.primary, heroDeep],
        ),
        borderRadius: BorderRadius.circular(AppConstants.radius * 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Pill(
            label: 'Light theme',
            background: colors.onPrimary.withValues(alpha: 0.18),
            foreground: colors.onPrimary,
          ),
          const SizedBox(height: AppConstants.spacingMd),
          Text(
            'Welcome back',
            style: context.textTheme.titleMedium?.copyWith(
              color: colors.onPrimary.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: AppConstants.spacingXs),
          Text(
            data.name,
            style: context.textTheme.headlineMedium?.copyWith(
              color: colors.onPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            '@${data.username}',
            style: context.textTheme.bodyMedium?.copyWith(
              color: colors.onPrimary.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
  }
}

/// Three stat cards, each on a different container colour to show the
/// primary / secondary / tertiary container roles side by side.
class _StatRow extends StatelessWidget {
  const _StatRow({required this.stats});

  final List<HomeStat> stats;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final palettes = <(Color, Color)>[
      (colors.primaryContainer, colors.onPrimaryContainer),
      (colors.secondaryContainer, colors.onSecondaryContainer),
      (colors.tertiaryContainer, colors.onTertiaryContainer),
    ];

    return Row(
      children: [
        for (var i = 0; i < stats.length; i++) ...[
          Expanded(
            child: _StatCard(
              stat: stats[i],
              background: palettes[i % palettes.length].$1,
              foreground: palettes[i % palettes.length].$2,
            ),
          ),
          if (i != stats.length - 1)
            const SizedBox(width: AppConstants.spacingMd),
        ],
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.stat,
    required this.background,
    required this.foreground,
  });

  final HomeStat stat;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppConstants.radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            stat.value,
            style: context.textTheme.titleLarge?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppConstants.spacingXs),
          Text(
            stat.label,
            style: context.textTheme.bodySmall?.copyWith(
              color: foreground.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
  }
}

/// A 2-column grid of swatches covering the main scheme roles. Each tile is
/// painted with its role colour and labelled in the matching on-colour, so
/// contrast is visible at a glance.
class _PaletteGrid extends StatelessWidget {
  const _PaletteGrid();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final roles = <(String, Color, Color)>[
      ('Primary', colors.primary, colors.onPrimary),
      ('Primary container', colors.primaryContainer, colors.onPrimaryContainer),
      ('Secondary', colors.secondary, colors.onSecondary),
      (
        'Secondary container',
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
      ('Tertiary', colors.tertiary, colors.onTertiary),
      (
        'Tertiary container',
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
      ),
      ('Error', colors.error, colors.onError),
      ('Error container', colors.errorContainer, colors.onErrorContainer),
      ('Surface', colors.surface, colors.onSurface),
      (
        'Surface highest',
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
      ),
      ('Inverse surface', colors.inverseSurface, colors.onInverseSurface),
      ('Inverse primary', colors.inversePrimary, colors.onSurface),
    ];

    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      mainAxisSpacing: AppConstants.spacingSm,
      crossAxisSpacing: AppConstants.spacingSm,
      childAspectRatio: 2.6,
      children: [
        for (final (label, color, onColor) in roles)
          _Swatch(label: label, color: color, onColor: onColor),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.label,
    required this.color,
    required this.onColor,
  });

  final String label;
  final Color color;
  final Color onColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      alignment: Alignment.bottomLeft,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppConstants.radius),
        // Outline so light swatches (surface/white) stay visible on the page.
        border: Border.all(color: context.colors.outlineVariant),
      ),
      child: Text(
        label,
        style: context.textTheme.labelLarge?.copyWith(
          color: onColor,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// A surface card holding the interactive Material components so their themed
/// colours (primary buttons, black focus ring, chips, switch, inverse-surface
/// snackbar) can be tried live.
class _ComponentsCard extends StatefulWidget {
  const _ComponentsCard();

  @override
  State<_ComponentsCard> createState() => _ComponentsCardState();
}

class _ComponentsCardState extends State<_ComponentsCard> {
  bool _switchOn = true;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppConstants.radius),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppConstants.spacingSm,
            runSpacing: AppConstants.spacingSm,
            children: [
              ElevatedButton(onPressed: () {}, child: const Text('Elevated')),
              FilledButton(onPressed: () {}, child: const Text('Filled')),
              OutlinedButton(onPressed: () {}, child: const Text('Outlined')),
              TextButton(onPressed: () {}, child: const Text('Text')),
            ],
          ),
          const SizedBox(height: AppConstants.spacingSm),
          Wrap(
            spacing: AppConstants.spacingSm,
            runSpacing: AppConstants.spacingSm,
            children: [
              Chip(label: const Text('Chip'), avatar: const Icon(Icons.star)),
              FilterChip(
                label: const Text('Filter'),
                selected: true,
                selectedColor: colors.primaryContainer,
                onSelected: (_) {},
              ),
              ActionChip(label: const Text('Action'), onPressed: () {}),
            ],
          ),
          const SizedBox(height: AppConstants.spacingMd),
          TextField(
            decoration: const InputDecoration(
              labelText: 'Your name',
              hintText: 'Focus me to see the accent',
            ),
          ),
          const SizedBox(height: AppConstants.spacingSm),
          Row(
            children: [
              Switch(
                value: _switchOn,
                onChanged: (v) => setState(() => _switchOn = v),
              ),
              const SizedBox(width: AppConstants.spacingSm),
              Text('Toggle', style: context.textTheme.bodyMedium),
              const Spacer(),
              TextButton.icon(
                onPressed: () => context.showSnackBar('Themed snackbar 🎨'),
                icon: const Icon(Icons.notifications_outlined),
                label: const Text('Snackbar'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: context.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

/// Small rounded label used inside the hero.
class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingMd,
        vertical: AppConstants.spacingXs,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppConstants.radius * 2),
      ),
      child: Text(
        label,
        style: context.textTheme.labelMedium?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
