import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

import '../../../../core/index.dart';
import '../../../webview/presentation/screens/video_player_screen.dart';

/// The course's promotional video, played inline at the top of the course
/// detail screen in place of the thumbnail hero.
///
/// - **YouTube** → IFrame player; fullscreen uses the player's own overlay, so
///   playback carries on without a reload.
/// - **Google Drive** → WebView embed of the `/preview` URL; fullscreen opens
///   [VideoPlayerScreen], as Drive's embed can't be lifted out of the page.
///
/// Anything else can't be embedded — check [canPlayInline] before showing this
/// and fall back to [openVideoPlayer].
class CoursePreviewPlayer extends StatefulWidget {
  const CoursePreviewPlayer({
    super.key,
    required this.url,
    required this.title,
    required this.onClose,
  });

  final String url;
  final String title;

  /// Stops the preview and hands the space back to the thumbnail hero.
  final VoidCallback onClose;

  static bool canPlayInline(String? url) =>
      youtubeVideoId(url) != null ||
      googleDriveEmbedUrl(url) != null ||
      vimeoEmbedUrl(url) != null;

  @override
  State<CoursePreviewPlayer> createState() => _CoursePreviewPlayerState();
}

class _CoursePreviewPlayerState extends State<CoursePreviewPlayer> {
  YoutubePlayerController? _ytController;
  WebViewController? _webController;
  bool _driveLoading = true;

  @override
  void initState() {
    super.initState();
    final videoId = youtubeVideoId(widget.url);
    if (videoId != null) {
      _ytController = YoutubePlayerController.fromVideoId(
        videoId: videoId,
        autoPlay: true,
        params: const YoutubePlayerParams(
          showControls: true,
          showFullscreenButton: true,
          strictRelatedVideos: true,
          enableCaption: false,
        ),
      );
      return;
    }
    final embedUrl =
        googleDriveEmbedUrl(widget.url) ?? vimeoEmbedUrl(widget.url);
    if (embedUrl != null) {
      _webController = WebViewController()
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
    }
  }

  @override
  void dispose() {
    _ytController?.close();
    super.dispose();
  }

  void _enterFullScreen() {
    final yt = _ytController;
    if (yt != null) {
      yt.enterFullScreen();
      return;
    }
    openVideoPlayer(context, url: widget.url, title: widget.title);
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ColoredBox(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _buildPlayer(),
            Positioned(
              top: AppConstants.spacingSm,
              left: AppConstants.spacingSm,
              child: _OverlayButton(
                icon: Icons.close_rounded,
                tooltip: 'Close preview',
                onTap: widget.onClose,
              ),
            ),
            Positioned(
              top: AppConstants.spacingSm,
              right: AppConstants.spacingSm,
              child: _OverlayButton(
                icon: Icons.fullscreen_rounded,
                tooltip: 'Fullscreen',
                onTap: _enterFullScreen,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayer() {
    final yt = _ytController;
    if (yt != null) {
      return YoutubePlayer(controller: yt, aspectRatio: 16 / 9);
    }
    final web = _webController;
    if (web != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          WebViewWidget(controller: web),
          if (_driveLoading)
            const Center(child: CircularProgressIndicator(color: Colors.white)),
        ],
      );
    }
    return const SizedBox.shrink();
  }
}

class _OverlayButton extends StatelessWidget {
  const _OverlayButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black.withValues(alpha: 0.55),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Icon(icon, color: Colors.white, size: 22),
          ),
        ),
      ),
    );
  }
}
