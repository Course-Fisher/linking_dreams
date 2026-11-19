import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

import '../../../../config/router/app_routes.dart';
import '../../../../core/index.dart';

/// Route arguments for [VideoPlayerScreen], passed via `extra` so the URL never
/// rides in the path.
class VideoPlayerArgs {
  const VideoPlayerArgs({required this.url, required this.title});

  final String url;
  final String title;
}

/// Opens [url] full-screen in [VideoPlayerScreen].
///
/// - YouTube links → in-app IFrame player (via `youtube_player_flutter`)
/// - Google Drive links → WebView embed of the Drive preview URL
/// - Vimeo links → WebView embed of the Vimeo player
/// - Anything else → external app / browser
///
/// Safe to call with whatever `videoUrl` the backend sent.
Future<void> openVideoPlayer(
  BuildContext context, {
  required String? url,
  required String title,
}) async {
  final isYT = isYouTubeLink(url);
  final isDrive = isDriveLink(url);
  final isVimeo = isVimeoLink(url);

  if (!isYT && !isDrive && !isVimeo) {
    final opened = await openExternalUrl(url);
    if (!opened && context.mounted) {
      context.showSnackBar("Couldn't open this video", isError: true);
    }
    return;
  }
  if (!context.mounted) return;
  context.pushNamed(
    AppRoutes.videoPlayer,
    extra: VideoPlayerArgs(url: url!, title: title),
  );
}

/// Full-screen, immersive lecture player.
///
/// Dispatches automatically on the URL type:
///   - **YouTube** — IFrame Player API via `youtube_player_flutter` (black
///     canvas, same layout as before)
///   - **Google Drive** — WebView embed of the `/preview` URL (dark scaffold,
///     same chrome — title + close + open-externally)
class VideoPlayerScreen extends StatefulWidget {
  const VideoPlayerScreen({super.key, required this.url, required this.title});

  final String url;
  final String title;

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  // ── YouTube ───────────────────────────────────────────────────────────────
  YoutubePlayerController? _ytController;

  // ── Google Drive ──────────────────────────────────────────────────────────
  WebViewController? _webController;
  double _driveProgress = 0;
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
          // Keep recommendations tied to this channel rather than the open web.
          strictRelatedVideos: true,
          enableCaption: false,
        ),
      );
    } else {
      final embedUrl =
          googleDriveEmbedUrl(widget.url) ?? vimeoEmbedUrl(widget.url);
      if (embedUrl != null) {
        _webController = WebViewController()
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..setBackgroundColor(Colors.black)
          ..setNavigationDelegate(
            NavigationDelegate(
              onProgress: (p) {
                if (mounted) setState(() => _driveProgress = p / 100);
              },
              onPageFinished: (_) {
                if (mounted) setState(() => _driveLoading = false);
              },
            ),
          )
          ..loadRequest(Uri.parse(embedUrl));
      }
    }
  }

  @override
  void dispose() {
    _ytController?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: Colors.black,
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.black.withValues(alpha: 0.35),
          elevation: 0,
          scrolledUnderElevation: 0,
          foregroundColor: Colors.white,
          systemOverlayStyle: SystemUiOverlayStyle.light,
          leading: IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close_rounded),
            onPressed: () => context.pop(),
          ),
          title: Text(
            widget.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.titleSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
          actions: [
            IconButton(
              tooltip: _ytController != null
                  ? 'Open in YouTube'
                  : 'Open in Google Drive',
              icon: const Icon(Icons.open_in_new_rounded),
              onPressed: () => openExternalUrl(widget.url),
            ),
          ],
          // Progress bar for the Drive WebView load
          bottom: _webController != null && _driveLoading
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(3),
                  child: LinearProgressIndicator(
                    value: _driveProgress == 0 ? null : _driveProgress,
                    minHeight: 3,
                    backgroundColor: Colors.white12,
                    color: Colors.white,
                  ),
                )
              : null,
        ),
        body: Center(child: _buildBody()),
      ),
    );
  }

  Widget _buildBody() {
    // ── YouTube ──────────────────────────────────────────────────────────────
    final ytCtrl = _ytController;
    if (ytCtrl != null) {
      return YoutubePlayer(controller: ytCtrl, aspectRatio: 16 / 9);
    }

    // ── Google Drive ─────────────────────────────────────────────────────────
    final webCtrl = _webController;
    if (webCtrl != null) {
      return SafeArea(top: false, child: WebViewWidget(controller: webCtrl));
    }

    // ── Fallback: unrecognised URL ────────────────────────────────────────────
    return _PlayerError(onOpenExternally: () => openExternalUrl(widget.url));
  }
}

/// A tappable 16:9 thumbnail that opens [url] in [VideoPlayerScreen].
///
/// Shows the YouTube thumbnail image (hi-res fallback to default quality) for
/// YouTube links, or a branded Drive play card for Drive links.
/// Use this inside an offer card or hero whenever the backend sends a video URL
/// instead of a static image.
class VideoThumbnail extends StatelessWidget {
  const VideoThumbnail({super.key, required this.url, required this.title});

  final String url;
  final String title;

  @override
  Widget build(BuildContext context) {
    final videoId = youtubeVideoId(url);
    final isDrive = isDriveLink(url);

    return GestureDetector(
      onTap: () => openVideoPlayer(context, url: url, title: title),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // ── Background ─────────────────────────────────────────────────
            if (videoId != null)
              Image.network(
                // hqdefault is 480 × 360; maxresdefault may 404 on old videos.
                'https://img.youtube.com/vi/$videoId/hqdefault.jpg',
                fit: BoxFit.cover,
                errorBuilder: (context, error, stack) =>
                    const ColoredBox(color: Colors.black),
              )
            else
              // Drive: solid dark background (the preview is inside the player).
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [const Color(0xFF1565C0), Colors.black],
                  ),
                ),
              ),

            // ── Dark scrim so the play button pops ─────────────────────────
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.10),
                    Colors.black.withValues(alpha: 0.55),
                  ],
                ),
              ),
            ),

            // ── Play button ────────────────────────────────────────────────
            Center(
              child: isDrive && videoId == null
                  ? _DrivePlayButton()
                  : _YouTubePlayButton(),
            ),
          ],
        ),
      ),
    );
  }
}

/// The iconic YouTube play button (red rounded rectangle + white triangle).
class _YouTubePlayButton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 68,
      height: 48,
      decoration: BoxDecoration(
        color: const Color(0xFFFF0000),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: const Icon(
        Icons.play_arrow_rounded,
        color: Colors.white,
        size: 34,
      ),
    );
  }
}

/// A Google Drive-branded play button for Drive video links.
class _DrivePlayButton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.15),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white54, width: 2),
          ),
          child: const Icon(
            Icons.play_arrow_rounded,
            color: Colors.white,
            size: 36,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.folder_rounded,
              color: Color(0xFF4285F4),
              size: 14,
            ),
            const SizedBox(width: 4),
            Text(
              'Google Drive',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.9),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Shown when the URL couldn't be resolved to any playable format.
class _PlayerError extends StatelessWidget {
  const _PlayerError({required this.onOpenExternally});

  final VoidCallback onOpenExternally;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppConstants.spacingLg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.videocam_off_rounded,
            size: 48,
            color: Colors.white70,
          ),
          const SizedBox(height: AppConstants.spacingMd),
          Text(
            "This video couldn't be played here",
            textAlign: TextAlign.center,
            style: context.textTheme.titleSmall?.copyWith(color: Colors.white),
          ),
          const SizedBox(height: AppConstants.spacingLg),
          FilledButton.icon(
            onPressed: onOpenExternally,
            icon: const Icon(Icons.open_in_new_rounded),
            label: const Text('Open externally'),
          ),
        ],
      ),
    );
  }
}
