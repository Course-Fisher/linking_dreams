import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

import '../../../../core/index.dart';

/// The pinned 16:9 player at the top of the learn screen.
///
/// Detects the URL type automatically:
///   - **YouTube** (`youtu.be`, `youtube.com/watch?v=…`) → IFrame player via
///     `youtube_player_flutter`.  The controller is kept alive across tab
///     switches; only re-created when the video ID actually changes.
///   - **Google Drive** (`drive.google.com/file/d/…`) → in-place WebView
///     rendering the `/preview` embed.  A fresh [WebViewController] is built
///     each time the URL changes (Drive preview pages don't support `loadUrl`
///     switching the way YouTube IDs do).
///   - **Anything else / null** → [placeholder] is shown instead.
class LearnPlayer extends StatefulWidget {
  const LearnPlayer({
    super.key,
    required this.videoUrl,
    required this.placeholder,
  });

  final String? videoUrl;
  final Widget placeholder;

  @override
  State<LearnPlayer> createState() => _LearnPlayerState();
}

class _LearnPlayerState extends State<LearnPlayer> {
  // ── YouTube ───────────────────────────────────────────────────────────────
  YoutubePlayerController? _ytController;

  // ── Google Drive ──────────────────────────────────────────────────────────
  WebViewController? _driveController;
  bool _driveLoading = true;

  @override
  void initState() {
    super.initState();
    _rebuild(null);
  }

  @override
  void didUpdateWidget(covariant LearnPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrl != widget.videoUrl) {
      _rebuild(oldWidget.videoUrl);
    }
  }

  /// Tears down stale controllers and sets up fresh ones for [widget.videoUrl].
  void _rebuild(String? previousUrl) {
    final url = widget.videoUrl?.trim();

    // ── YouTube ──────────────────────────────────────────────────────────────
    final newId = youtubeVideoId(url);
    if (newId != null) {
      // Clear any Drive controller from a previous URL.
      _driveController = null;
      _driveLoading = true;

      final prevId = youtubeVideoId(previousUrl);
      if (_ytController == null) {
        // First time or switching from Drive → create a new controller.
        _ytController = YoutubePlayerController.fromVideoId(
          videoId: newId,
          autoPlay: false,
          params: const YoutubePlayerParams(
            showControls: true,
            showFullscreenButton: true,
            strictRelatedVideos: true,
            enableCaption: false,
          ),
        );
      } else if (newId != prevId) {
        // Same player, different video — swap in place without a full rebuild.
        _ytController!.loadVideoById(videoId: newId);
      }
      return;
    }

    // Navigating away from YouTube — release the controller.
    _ytController?.close();
    _ytController = null;

    // ── Google Drive ──────────────────────────────────────────────────────────
    final embedUrl = googleDriveEmbedUrl(url);
    if (embedUrl != null) {
      _driveLoading = true;
      _driveController = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.black)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageFinished: (_) {
              if (mounted) setState(() => _driveLoading = false);
            },
          ),
        )
        ..loadRequest(Uri.parse(embedUrl));
      return;
    }

    // Nothing playable — clear Drive controller too.
    _driveController = null;
    _driveLoading = true;
  }

  @override
  void dispose() {
    _ytController?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ColoredBox(
        color: Colors.black,
        child: _buildContent(),
      ),
    );
  }

  Widget _buildContent() {
    // ── YouTube inline player ─────────────────────────────────────────────────
    final ytCtrl = _ytController;
    if (ytCtrl != null) {
      return YoutubePlayer(controller: ytCtrl, aspectRatio: 16 / 9);
    }

    // ── Drive WebView inline ──────────────────────────────────────────────────
    final driveCtrl = _driveController;
    if (driveCtrl != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          WebViewWidget(controller: driveCtrl),
          // Thin loading shimmer while the Drive preview page loads.
          if (_driveLoading)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(
                minHeight: 2,
                backgroundColor: Colors.transparent,
                color: Colors.white54,
              ),
            ),
        ],
      );
    }

    // ── Placeholder (locked / no recording / unrecognised URL) ───────────────
    return widget.placeholder;
  }
}
