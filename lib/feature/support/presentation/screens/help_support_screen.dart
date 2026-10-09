import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';

/// Help & support: the platform's contact channels (`GET /settings/contact`)
/// up top — the thing a stuck student actually needs — and the FAQs
/// (`GET /faqs`) below, grouped by category and expandable one at a time.
class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider<SupportCubit>(
      create: (_) => locator<SupportCubit>()..load(),
      child: const _HelpSupportView(),
    );
  }
}

class _HelpSupportView extends StatelessWidget {
  const _HelpSupportView();

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<SupportCubit>();
    return BaseScaffoldWrapper(
      appBar: AppBar(title: const Text('Help & support')),
      onPullToRefresh: cubit.load,
      isScreenScrollable: true,
      body: BlocBuilder<SupportCubit, SupportState>(
        builder: (context, state) {
          return AnimatedContentSwitcher(
            expand: true,
            child: switch (state.status) {
              SupportStatus.loading => const Center(
                key: ValueKey('loading'),
                child: CircularProgressIndicator(),
              ),
              SupportStatus.failure => AppErrorView(
                key: const ValueKey('failure'),
                failure: state.failure!,
                onRetry: cubit.load,
              ),
              SupportStatus.success => _SupportBody(
                key: const ValueKey('success'),
                state: state,
              ),
            },
          );
        },
      ),
    );
  }
}

class _SupportBody extends StatelessWidget {
  const _SupportBody({super.key, required this.state});

  final SupportState state;

  @override
  Widget build(BuildContext context) {
    final contact = state.contact;
    final groups = state.faqsByCategory;
    final hasContact = contact != null && !contact.isEmpty;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: AppConstants.spacingMd),
      children: [
        if (hasContact) ...[
          _SectionLabel('Contact us'),
          const SizedBox(height: AppConstants.spacingSm),
          _ContactCard(contact: contact),
          const SizedBox(height: AppConstants.spacingLg),
        ],
        if (state.faqs.isEmpty && !hasContact)
          const PremiumEmptyView(
            icon: Icons.help_outline_rounded,
            title: 'Nothing here yet',
            message: 'Help articles and contact details will appear here.',
          )
        else if (state.faqs.isNotEmpty) ...[
          _SectionLabel('Frequently asked questions'),
          const SizedBox(height: AppConstants.spacingSm),
          for (final entry in groups.entries) ...[
            if (entry.key.isNotEmpty) ...[
              const SizedBox(height: AppConstants.spacingSm),
              Text(
                entry.key,
                style: context.textTheme.labelLarge?.copyWith(
                  color: context.colors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppConstants.spacingXs),
            ],
            for (final faq in entry.value) _FaqTile(faq: faq),
          ],
        ],
        const SizedBox(height: AppConstants.spacingXl),
      ],
    );
  }
}

/// Every channel the backend set, each tappable: phone dials, WhatsApp opens
/// the chat, email composes, links open in the browser. Long-press copies.
class _ContactCard extends StatelessWidget {
  const _ContactCard({required this.contact});

  final ContactInfoModel contact;

  @override
  Widget build(BuildContext context) {
    final rows = <_ContactRow>[
      if (contact.phone != null)
        _ContactRow(
          icon: Icons.phone_outlined,
          label: 'Phone',
          value: contact.phone!,
          uri: Uri.parse('tel:${_digits(contact.phone!)}'),
        ),
      if (contact.whatsapp != null)
        _ContactRow(
          icon: Icons.chat_outlined,
          label: 'WhatsApp',
          value: contact.whatsapp!,
          uri: Uri.parse('https://wa.me/${_digits(contact.whatsapp!)}'),
        ),
      if (contact.email != null)
        _ContactRow(
          icon: Icons.mail_outline_rounded,
          label: 'Email',
          value: contact.email!,
          uri: Uri.parse('mailto:${contact.email}'),
        ),
      if (contact.website != null)
        _ContactRow(
          icon: Icons.language_rounded,
          label: 'Website',
          value: contact.website!,
          uri: _webUri(contact.website!),
        ),
      if (contact.facebook != null)
        _ContactRow(
          icon: Icons.facebook_rounded,
          label: 'Facebook',
          value: contact.facebook!,
          uri: _webUri(contact.facebook!),
        ),
      if (contact.instagram != null)
        _ContactRow(
          icon: Icons.camera_alt_outlined,
          label: 'Instagram',
          value: contact.instagram!,
          uri: _webUri(contact.instagram!),
        ),
      if (contact.address != null)
        _ContactRow(
          icon: Icons.place_outlined,
          label: 'Address',
          value: contact.address!,
        ),
      if (contact.supportHours != null)
        _ContactRow(
          icon: Icons.schedule_rounded,
          label: 'Support hours',
          value: contact.supportHours!,
        ),
    ];
    final colors = context.colors;
    return CustomCard(
      child: Column(
        children: [
          for (final (i, row) in rows.indexed) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: AppConstants.spacingMd,
                endIndent: AppConstants.spacingMd,
                color: colors.outlineVariant.withValues(alpha: 0.7),
              ),
            row,
          ],
        ],
      ),
    );
  }

  /// `+977-98 000 00000` → `+97798000000000`: what `tel:` and `wa.me` take.
  static String _digits(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[^\d+]'), '');
    return cleaned;
  }

  static Uri? _webUri(String raw) {
    final value = raw.trim();
    return Uri.tryParse(value.contains('://') ? value : 'https://$value');
  }
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({
    required this.icon,
    required this.label,
    required this.value,
    this.uri,
  });

  final IconData icon;
  final String label;
  final String value;

  /// What a tap opens; null for a row that's only information (an address).
  final Uri? uri;

  Future<void> _open(BuildContext context) async {
    final target = uri;
    if (target == null) return;
    try {
      final ok = await launchUrl(target, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) _copy(context);
    } catch (_) {
      if (context.mounted) _copy(context);
    }
  }

  void _copy(BuildContext context) {
    Clipboard.setData(ClipboardData(text: value));
    context.showSnackBar('$label copied');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ListTile(
      onTap: uri == null ? null : () => _open(context),
      onLongPress: () => _copy(context),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: colors.primary.withValues(alpha: 0.1),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 20, color: colors.primary),
      ),
      title: Text(
        label,
        style: context.textTheme.labelSmall?.copyWith(
          color: colors.onSurfaceVariant,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(
        value,
        style: context.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: colors.onSurface,
        ),
      ),
      trailing: uri == null
          ? null
          : Icon(
              Icons.open_in_new_rounded,
              size: 18,
              color: colors.onSurfaceVariant,
            ),
    );
  }
}

/// One expandable FAQ. The answer may be rich text from the admin editor, so
/// it's stripped to plain text here.
class _FaqTile extends StatelessWidget {
  const _FaqTile({required this.faq});

  final FaqModel faq;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppConstants.spacingSm),
      child: Container(
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(AppConstants.radius),
          border: Border.all(color: colors.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: Theme(
          // No divider lines around the expanded tile — the border is enough.
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(
              horizontal: AppConstants.spacingMd,
            ),
            childrenPadding: const EdgeInsets.fromLTRB(
              AppConstants.spacingMd,
              0,
              AppConstants.spacingMd,
              AppConstants.spacingMd,
            ),
            title: Text(
              faq.question,
              style: context.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  stripHtml(faq.answer),
                  style: context.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: context.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
  );
}
