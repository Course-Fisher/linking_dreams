import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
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
/// YouTube links play in-app via the IFrame player; anything else (a direct
/// file, an unparseable link) falls back to the external app — so this is safe
/// to call with whatever `videoUrl` the backend sent.
Future<void> openVideoPlayer(
  BuildContext context, {
  required String? url,
  required String title,
}) async {
  if (youtubeVideoId(url) == null) {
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

/// Full-screen, immersive lecture player built on `youtube_player_flutter`
/// (the IFrame Player API — the raw webview embed is blocked by YouTube).
///
/// Black canvas, a translucent top bar (title, close, open-in-YouTube), and the
/// 16:9 player centred in the viewport. The player's own controls handle
/// play/seek and a fullscreen toggle; rotating the phone to landscape also goes
/// fullscreen (the app doesn't lock orientation).
class VideoPlayerScreen extends StatefulWidget {
  const VideoPlayerScreen({super.key, required this.url, required this.title});

  final String url;
  final String title;

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  YoutubePlayerController? _controller;

  @override
  void initState() {
    super.initState();
    final videoId = youtubeVideoId(widget.url);
    if (videoId != null) {
      _controller = YoutubePlayerController.fromVideoId(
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
    }
  }

  @override
  void dispose() {
    _controller?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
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
              tooltip: 'Open in YouTube',
              icon: const Icon(Icons.open_in_new_rounded),
              onPressed: () => openExternalUrl(widget.url),
            ),
          ],
        ),
        body: Center(
          child: controller == null
              ? _PlayerError(
                  onOpenExternally: () => openExternalUrl(widget.url),
                )
              : YoutubePlayer(controller: controller, aspectRatio: 16 / 9),
        ),
      ),
    );
  }
}

/// Shown when the URL couldn't be resolved to a YouTube video — offers the
/// external app as an escape hatch.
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
            label: const Text('Open in YouTube'),
          ),
        ],
      ),
    );
  }
}
