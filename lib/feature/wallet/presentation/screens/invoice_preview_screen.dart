import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/index.dart';

/// Full-screen preview of a downloaded invoice PDF, with "Save to device" and
/// share actions.
///
/// Takes the bytes rather than a URL: the invoice is served behind the session
/// token (`GET /transactions/:id/invoice`), so the caller fetches it and this
/// screen only renders, saves and shares what it was handed.
class InvoicePreviewScreen extends StatefulWidget {
  const InvoicePreviewScreen({
    super.key,
    required this.bytes,
    required this.fileName,
  });

  final Uint8List bytes;

  /// Suggested name for the saved / shared file, e.g. `invoice-42.pdf`.
  final String fileName;

  @override
  State<InvoicePreviewScreen> createState() => _InvoicePreviewScreenState();
}

class _InvoicePreviewScreenState extends State<InvoicePreviewScreen> {
  bool _saving = false;
  bool _renderFailed = false;
  int _page = 0;
  int _pages = 0;

  /// Writes the PDF to a location the student picks in the system save dialog
  /// (Downloads / Files) — the one way to land a file in shared storage on
  /// both platforms without asking for a storage permission.
  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final path = await FilePicker.saveFile(
        dialogTitle: 'Save invoice',
        fileName: widget.fileName,
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        bytes: widget.bytes,
      );
      if (!mounted) return;
      // Null means the student backed out of the dialog — nothing to report.
      if (path != null) context.showSnackBar('Invoice saved to your device');
    } catch (e, st) {
      AppLogger.e(
        'Invoice save failed',
        name: 'WALLET',
        error: e,
        stackTrace: st,
      );
      if (mounted) {
        context.showSnackBar("Couldn't save the invoice", isError: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _share(BuildContext buttonContext) async {
    // iPad anchors its share popover to these bounds.
    final box = buttonContext.findRenderObject() as RenderBox?;
    final origin = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              widget.bytes,
              mimeType: 'application/pdf',
              name: widget.fileName,
            ),
          ],
          fileNameOverrides: [widget.fileName],
          sharePositionOrigin: origin,
        ),
      );
    } catch (e, st) {
      AppLogger.e(
        'Invoice share failed',
        name: 'WALLET',
        error: e,
        stackTrace: st,
      );
      if (mounted) {
        context.showSnackBar("Couldn't share the invoice", isError: true);
      }
    }
  }

  void _onRenderError(Object? error) {
    AppLogger.e('Invoice preview failed', name: 'WALLET', error: error);
    if (mounted) setState(() => _renderFailed = true);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Invoice'),
        actions: [
          Builder(
            builder: (buttonContext) => IconButton(
              tooltip: 'Share',
              icon: const Icon(Icons.ios_share_rounded),
              onPressed: () => _share(buttonContext),
            ),
          ),
        ],
      ),
      // A neutral mat behind the pages, so the sheet reads as a document.
      backgroundColor: colors.surfaceContainerLow,
      body: _renderFailed
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(AppConstants.spacingLg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.picture_as_pdf_outlined,
                      size: 40,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(height: AppConstants.spacingSm),
                    Text(
                      "This invoice can't be previewed here. You can still "
                      'save it to your device.',
                      textAlign: TextAlign.center,
                      style: context.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : Stack(
              children: [
                PDFView(
                  pdfData: widget.bytes,
                  // Invoices read top to bottom; snapping page by page fights
                  // that on a one- or two-page document.
                  pageSnap: false,
                  pageFling: false,
                  backgroundColor: colors.surfaceContainerLow,
                  onRender: (pages) {
                    if (mounted) setState(() => _pages = pages ?? 0);
                  },
                  onPageChanged: (page, total) {
                    if (!mounted) return;
                    setState(() {
                      _page = page ?? 0;
                      _pages = total ?? _pages;
                    });
                  },
                  onError: _onRenderError,
                  onPageError: (_, error) => _onRenderError(error),
                ),
                if (_pages > 1)
                  Positioned(
                    top: AppConstants.spacingSm,
                    right: AppConstants.spacingSm,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(
                          AppConstants.radius,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppConstants.spacingSm,
                          vertical: 4,
                        ),
                        child: Text(
                          '${_page + 1} / $_pages',
                          style: context.textTheme.labelMedium?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.all(AppConstants.spacingMd),
        child: CustomButton(
          text: 'Save to device',
          icon: const Icon(Icons.download_rounded, size: 18),
          isLoading: _saving,
          onPressed: _saving ? null : _save,
        ),
      ),
    );
  }
}
