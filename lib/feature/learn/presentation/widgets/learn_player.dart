import 'package:flutter/material.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

import '../../../../core/index.dart';

/// The pinned 16:9 player at the top of the learn screen.
///
/// Plays a YouTube [videoUrl] inline (via `youtube_player_flutter`), swapping
/// the video in place when the selection changes. When there's nothing playable
/// (locked, scheduled with no recording, or a non-YouTube url) it shows
/// [placeholder] instead.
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
  YoutubePlayerController? _controller;

  @override
  void initState() {
    super.initState();
    _syncController(null);
  }

  @override
  void didUpdateWidget(covariant LearnPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrl != widget.videoUrl) {
      _syncController(youtubeVideoId(oldWidget.videoUrl));
    }
  }

  /// Reconciles the controller with the current [widget.videoUrl].
  void _syncController(String? previousId) {
    final id = youtubeVideoId(widget.videoUrl);
    if (id == null) {
      // Nothing playable — drop any live controller and show the placeholder.
      _controller?.close();
      _controller = null;
      return;
    }
    if (_controller == null) {
      _controller = YoutubePlayerController.fromVideoId(
        videoId: id,
        autoPlay: false,
        params: const YoutubePlayerParams(
          showControls: true,
          showFullscreenButton: true,
          strictRelatedVideos: true,
          enableCaption: false,
        ),
      );
    } else if (id != previousId) {
      _controller!.loadVideoById(videoId: id);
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
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ColoredBox(
        color: Colors.black,
        child: controller == null
            ? widget.placeholder
            : YoutubePlayer(controller: controller, aspectRatio: 16 / 9),
      ),
    );
  }
}
