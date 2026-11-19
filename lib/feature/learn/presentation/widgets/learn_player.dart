import 'package:flutter/material.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

import '../../../../core/index.dart';

/// The pinned 16:9 player at the top of the learn screen.
///
/// Detects the URL type automatically:
///   - **YouTube** (`youtu.be`, `youtube.com/watch?v=…`) → IFrame player via
///     `youtube_player_flutter`.  The controller is kept alive across tab
///     switches; only re-created when the video ID actually changes.
///   - **Any other link** (Google Drive, Vimeo, a raw file URL, …) → a panel
///     with an "Open recording" button that hands the URL to the browser or
///     the owning app.  Nothing but YouTube plays inside the app: Drive and
///     friends gate playback behind sign-in, and their embeds break silently
///     in a WebView, so the external app is the reliable path.
///   - **Null / empty** → [placeholder] is shown instead.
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
  YoutubePlayerController? _ytController;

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

  /// Tears down a stale controller and sets up a fresh one for
  /// [widget.videoUrl]. Non-YouTube URLs need no controller at all — they're
  /// rendered as an open-externally panel.
  void _rebuild(String? previousUrl) {
    final newId = youtubeVideoId(widget.videoUrl?.trim());
    if (newId == null) {
      // Navigating away from YouTube — release the controller.
      _ytController?.close();
      _ytController = null;
      return;
    }

    if (_ytController == null) {
      // First time, or switching in from an external link.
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
    } else if (newId != youtubeVideoId(previousUrl)) {
      // Same player, different video — swap in place without a full rebuild.
      _ytController!.loadVideoById(videoId: newId);
    }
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
      child: ColoredBox(color: Colors.black, child: _buildContent()),
    );
  }

  Widget _buildContent() {
    // ── YouTube inline player ─────────────────────────────────────────────────
    final ytCtrl = _ytController;
    if (ytCtrl != null) {
      return YoutubePlayer(controller: ytCtrl, aspectRatio: 16 / 9);
    }

    // ── Everything else → hand it to the browser / owning app ────────────────
    final url = widget.videoUrl?.trim() ?? '';
    if (url.isNotEmpty) return _ExternalVideoPanel(url: url);

    // ── Placeholder (locked / no recording) ──────────────────────────────────
    return widget.placeholder;
  }
}

/// Stand-in for the player when the recording lives somewhere we can't embed.
///
/// Reads as a video poster rather than a form: the whole 16:9 tile is the tap
/// target, with a quiet glyph and a one-line caption. A filled button here
/// would out-shout the class title and the tabs below it — this is a fallback,
/// not the screen's main action.
class _ExternalVideoPanel extends StatelessWidget {
  const _ExternalVideoPanel({required this.url});

  final String url;

  Future<void> _open(BuildContext context) async {
    final opened = await openExternalUrl(url);
    if (!opened && context.mounted) {
      context.showSnackBar("Couldn't open this recording", isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = isDriveLink(url)
        ? 'Watch on Google Drive'
        : 'Watch this recording';

    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: () => _open(context),
        splashColor: Colors.white10,
        highlightColor: Colors.white10,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.10),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                color: Colors.white,
                size: 30,
              ),
            ),
            const SizedBox(height: AppConstants.spacingSm),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.spacingMd,
              ),
              child: Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.labelMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.open_in_new_rounded,
                  size: 12,
                  color: Colors.white.withValues(alpha: 0.55),
                ),
                const SizedBox(width: 4),
                Text(
                  'Opens outside the app',
                  style: context.textTheme.labelSmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.55),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
