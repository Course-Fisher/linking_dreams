import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../../webview/presentation/screens/web_view_screen.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';

/// Every certificate the student has earned (`GET /certificates`), newest
/// first. Tapping one opens it: images inline, PDFs in the in-app browser.
/// This is where `certificate_issued` notifications land too.
class CertificatesScreen extends StatelessWidget {
  const CertificatesScreen({super.key, this.highlightCourseId});

  /// From a notification: the course whose certificate to open straight away.
  final int? highlightCourseId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<CertificatesCubit>(
      create: (_) => locator<CertificatesCubit>()..load(),
      child: _CertificatesView(highlightCourseId: highlightCourseId),
    );
  }
}

class _CertificatesView extends StatefulWidget {
  const _CertificatesView({this.highlightCourseId});

  final int? highlightCourseId;

  @override
  State<_CertificatesView> createState() => _CertificatesViewState();
}

class _CertificatesViewState extends State<_CertificatesView> {
  bool _autoOpened = false;

  /// A deep link for one course opens that certificate once the list lands —
  /// once, so backing out of the viewer doesn't bounce straight back in.
  void _maybeAutoOpen(BuildContext context, CertificatesState state) {
    final courseId = widget.highlightCourseId;
    if (_autoOpened || courseId == null) return;
    if (state.status != CertificatesStatus.success) return;
    _autoOpened = true;
    for (final c in state.certificates) {
      if (c.courseId == courseId && c.hasFile) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) openCertificate(context, c);
        });
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CertificatesCubit>();
    return BaseScaffoldWrapper(
      appBar: AppBar(title: const Text('Certificates')),
      onPullToRefresh: cubit.load,
      isScreenScrollable: true,
      body: BlocConsumer<CertificatesCubit, CertificatesState>(
        listener: _maybeAutoOpen,
        builder: (context, state) {
          return AnimatedContentSwitcher(
            expand: true,
            child: switch (state.status) {
              CertificatesStatus.loading => const Center(
                key: ValueKey('loading'),
                child: CircularProgressIndicator(),
              ),
              CertificatesStatus.failure => AppErrorView(
                key: const ValueKey('failure'),
                failure: state.failure!,
                onRetry: cubit.load,
              ),
              CertificatesStatus.success when state.certificates.isEmpty =>
                PremiumEmptyView(
                  key: const ValueKey('empty'),
                  icon: Icons.workspace_premium_outlined,
                  title: 'No certificates yet',
                  message:
                      'Finish a course and your certificate will show up '
                      'here the moment the last class ends.',
                  actionLabel: 'Go to My Learning',
                  onAction: () => context.goNamed(AppRoutes.myLearning),
                ),
              CertificatesStatus.success => ListView.separated(
                key: const ValueKey('list'),
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(
                  vertical: AppConstants.spacingMd,
                ),
                itemCount: state.certificates.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: AppConstants.spacingSm),
                itemBuilder: (context, index) =>
                    _CertificateCard(certificate: state.certificates[index]),
              ),
            },
          );
        },
      ),
    );
  }
}

/// Opens [certificate]'s file: an image gets the inline zoomable viewer, a
/// PDF goes to the in-app browser. A certificate without a file (still being
/// generated) says so.
Future<void> openCertificate(
  BuildContext context,
  CertificateModel certificate,
) async {
  final url = certificate.fileUrl?.trim();
  if (url == null || url.isEmpty) {
    context.showSnackBar('This certificate is still being prepared');
    return;
  }
  if (certificate.isImage) {
    await showDialog<void>(
      context: context,
      builder: (_) => _CertificateImageViewer(certificate: certificate),
    );
    return;
  }
  context.pushNamed(
    AppRoutes.webView,
    extra: WebViewArgs(
      url: url,
      title: certificate.courseTitle ?? 'Certificate',
    ),
  );
}

class _CertificateCard extends StatelessWidget {
  const _CertificateCard({required this.certificate});

  final CertificateModel certificate;

  Future<void> _share(BuildContext context) async {
    final url = certificate.fileUrl;
    if (url == null) return;
    final box = context.findRenderObject() as RenderBox?;
    final origin = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    final title = certificate.courseTitle ?? 'my course';
    final verify = certificate.verifyUid;
    await SharePlus.instance.share(
      ShareParams(
        text: [
          'I completed "$title" on ${AppConstants.appName}! 🎓',
          url,
          if (verify != null) 'Verification ID: $verify',
        ].join('\n'),
        subject: 'Certificate — $title',
        sharePositionOrigin: origin,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final issued = certificate.issuedAt;
    return CustomCard(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppConstants.radius),
        onTap: () => openCertificate(context, certificate),
        child: Padding(
          padding: const EdgeInsets.all(AppConstants.spacingMd),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.ratingStar.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(AppConstants.radius),
                ),
                child: const Icon(
                  Icons.workspace_premium_rounded,
                  color: AppColors.ratingStar,
                  size: 26,
                ),
              ),
              const SizedBox(width: AppConstants.spacingMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      certificate.courseTitle ?? 'Certificate',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (issued != null)
                          'Issued ${DateFormat.yMMMd().format(issued.toLocal())}',
                        if (certificate.verifyUid != null)
                          'ID ${certificate.verifyUid}',
                        if (!certificate.hasFile) 'Preparing…',
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (certificate.hasFile)
                IconButton(
                  tooltip: 'Share',
                  onPressed: () => _share(context),
                  icon: const Icon(Icons.share_outlined, size: 20),
                )
              else
                Icon(
                  Icons.hourglass_top_rounded,
                  size: 20,
                  color: colors.onSurfaceVariant,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full-screen zoomable image, with a share action in the bar.
class _CertificateImageViewer extends StatelessWidget {
  const _CertificateImageViewer({required this.certificate});

  final CertificateModel certificate;

  @override
  Widget build(BuildContext context) {
    return Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(certificate.courseTitle ?? 'Certificate'),
          actions: [
            IconButton(
              tooltip: 'Open in browser',
              onPressed: () => openExternalUrl(certificate.fileUrl),
              icon: const Icon(Icons.open_in_new_rounded),
            ),
          ],
        ),
        body: InteractiveViewer(
          maxScale: 5,
          child: Center(
            child: Image.network(
              certificate.fileUrl!,
              fit: BoxFit.contain,
              loadingBuilder: (_, child, progress) => progress == null
                  ? child
                  : const Center(child: CircularProgressIndicator()),
              errorBuilder: (_, _, _) => const Padding(
                padding: EdgeInsets.all(AppConstants.spacingLg),
                child: Text(
                  "Couldn't load the certificate",
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
