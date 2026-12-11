import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../core/index.dart';

/// Downloads a class file and saves it to the device under [fileName] (the
/// system save dialog), then offers to open it. Shows progress while the
/// file comes down.
class FileDownloadButton extends StatefulWidget {
  const FileDownloadButton({
    super.key,
    required this.url,
    required this.fileName,
    this.mimeType,
    this.size = 20,
  });

  final String url;
  final String fileName;
  final String? mimeType;
  final double size;

  @override
  State<FileDownloadButton> createState() => _FileDownloadButtonState();
}

class _FileDownloadButtonState extends State<FileDownloadButton> {
  bool _busy = false;
  double? _progress;

  Future<void> _download() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _progress = null;
    });
    Uint8List? bytes;
    try {
      bytes = await FileDownload.fetch(
        widget.url,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
    } catch (e) {
      AppLogger.e('Download failed: ${widget.url} — $e', name: 'FILES');
      if (mounted) {
        context.showSnackBar("Couldn't download this file", isError: true);
      }
    }
    if (!mounted) return;
    setState(() => _busy = false);
    final data = bytes;
    if (data == null) return;

    try {
      final saved = await FileDownload.save(data, fileName: widget.fileName);
      if (!mounted || saved == null) return;
      context.showSnackBar(
        '${widget.fileName} saved',
        actionLabel: 'Open',
        onAction: () => _open(data),
      );
    } catch (e) {
      AppLogger.e('Save failed: $e', name: 'FILES');
      if (!mounted) return;
      // Some devices have no save dialog; the share sheet still lets the
      // student keep or open the file.
      await _open(data);
    }
  }

  Future<void> _open(Uint8List data) async {
    final box = context.findRenderObject() as RenderBox?;
    final origin = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    try {
      await FileDownload.openFile(
        data,
        fileName: widget.fileName,
        mimeType: widget.mimeType,
        origin: origin,
      );
    } catch (_) {
      if (mounted) {
        context.showSnackBar("Couldn't open this file", isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return IconButton(
      tooltip: 'Download',
      visualDensity: VisualDensity.compact,
      onPressed: _busy ? null : _download,
      icon: _busy
          ? SizedBox(
              width: widget.size,
              height: widget.size,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                value: _progress,
                color: colors.primary,
              ),
            )
          : Icon(
              Icons.download_rounded,
              size: widget.size,
              color: colors.primary,
            ),
    );
  }
}
