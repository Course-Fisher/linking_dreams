import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../core/index.dart';

/// Route arguments for [WebViewScreen], passed via `extra` (the URL never rides
/// in the path so it can't be deep-linked into unexpectedly).
class WebViewArgs {
  const WebViewArgs({required this.url, this.title});

  final String url;
  final String? title;
}

/// A themed in-app browser: an [AppBar] with the page title + close, a thin
/// load-progress bar, and the page itself. Used for external web flows we want
/// to keep inside the app — e.g. the "Become an instructor" dashboard sign-up.
///
/// Built to load client-side-rendered SPAs (React/Vite): JavaScript is on, a
/// desktop-class user agent is set, and a watchdog surfaces a retry screen if
/// the page stalls. Failures capture the real error/console detail so blank
/// pages are diagnosable instead of silent.
class WebViewScreen extends StatefulWidget {
  const WebViewScreen({super.key, required this.url, this.title});

  final String url;
  final String? title;

  @override
  State<WebViewScreen> createState() => _WebViewScreenState();
}

class _WebViewScreenState extends State<WebViewScreen> {
  late final WebViewController _controller;

  /// If the page hasn't finished within this window, we stop the infinite
  /// spinner and offer retry / open-in-browser.
  static const Duration _loadTimeout = Duration(seconds: 30);

  double _progress = 0;
  bool _loading = true;
  bool _hasError = false;
  String? _errorDetail;
  Timer? _watchdog;

  /// The URL of the document currently in the main frame. Updated on each
  /// top-level navigation so we can tell a failed *page* load apart from a
  /// failed *sub-resource* (an API/XHR/beacon) — see [onHttpError below].
  late String _currentUrl = _url;

  /// Normalised, always-schemed URL (tolerant of scheme-less input).
  String get _url =>
      widget.url.contains('://') ? widget.url : 'https://${widget.url}';

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      // Use the platform's native WebView user agent — the site's backend
      // validates request origin/UA, so a spoofed UA can trip a 403.
      // Surface JS console errors — the usual smoking gun for a blank SPA
      // (module load failure, uncaught error). Logged, and the last one is
      // shown on the error screen if the load fails.
      ..setOnConsoleMessage((message) {
        if (message.level == JavaScriptLogLevel.error) {
          _errorDetail = message.message;
          AppLogger.e('WebView console: ${message.message}');
        }
      })
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (mounted) setState(() => _progress = progress / 100);
          },
          onPageStarted: (url) {
            _currentUrl = url;
            _armWatchdog();
            if (mounted) {
              setState(() {
                _loading = true;
                _hasError = false;
              });
            }
          },
          onPageFinished: (_) {
            _watchdog?.cancel();
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (error) {
            AppLogger.e(
              'WebView resource error [${error.errorCode}] '
              'mainFrame=${error.isForMainFrame}: ${error.description}',
            );
            // Only a main-frame failure blanks the page; sub-resource errors
            // (a font, an analytics beacon) shouldn't trip the error screen.
            if (error.isForMainFrame == true) {
              _fail('${error.description} (code ${error.errorCode})');
            }
          },
          onHttpError: (error) {
            final status = error.response?.statusCode;
            final uri = error.request?.uri.toString();
            AppLogger.e('WebView HTTP error: $status $uri');
            // Android fires this for EVERY resource, not just the page — a
            // background API call returning 403 (e.g. an unauthenticated
            // `get-session`) is normal and must NOT blank the page. Only fail
            // when the error is for the document we're actually navigating to.
            if (status != null && status >= 400 && uri == _currentUrl) {
              _fail('HTTP $status');
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(_url));
    _armWatchdog();
  }

  /// (Re)start the stall watchdog for the current load.
  void _armWatchdog() {
    _watchdog?.cancel();
    _watchdog = Timer(_loadTimeout, () {
      if (mounted && _loading) {
        _fail('Timed out after ${_loadTimeout.inSeconds}s');
      }
    });
  }

  void _fail(String detail) {
    if (!mounted) return;
    setState(() {
      _hasError = true;
      _loading = false;
      _errorDetail ??= detail;
    });
  }

  void _reload() {
    _errorDetail = null;
    setState(() {
      _hasError = false;
      _loading = true;
    });
    _armWatchdog();
    _controller.loadRequest(Uri.parse(_url));
  }

  @override
  void dispose() {
    _watchdog?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => context.pop(),
        ),
        title: Text(
          widget.title ?? AppConstants.appName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'Open in browser',
            icon: const Icon(Icons.open_in_new_rounded),
            onPressed: () => openExternalUrl(_url),
          ),
        ],
        // A thin load-progress bar sitting under the app bar.
        bottom: _loading && !_hasError
            ? PreferredSize(
                preferredSize: const Size.fromHeight(3),
                child: LinearProgressIndicator(
                  value: _progress == 0 ? null : _progress,
                  minHeight: 3,
                  backgroundColor: colors.outlineVariant.withValues(alpha: 0.4),
                ),
              )
            : null,
      ),
      body: SafeArea(
        top: false,
        child: _hasError
            ? _WebViewError(
                detail: _errorDetail,
                onRetry: _reload,
                onOpenExternally: () => openExternalUrl(_url),
              )
            : WebViewWidget(controller: _controller),
      ),
    );
  }
}

/// Error state for a failed load — friendly copy, a retry, and an "open in
/// browser" escape hatch, plus the technical detail (small) so a blank page is
/// diagnosable from a screenshot.
class _WebViewError extends StatelessWidget {
  const _WebViewError({
    required this.onRetry,
    required this.onOpenExternally,
    this.detail,
  });

  final String? detail;
  final VoidCallback onRetry;
  final VoidCallback onOpenExternally;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.spacingLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.wifi_off_rounded,
              size: 56,
              color: colors.onSurfaceVariant,
            ),
            const SizedBox(height: AppConstants.spacingMd),
            Text(
              "Couldn't load the page",
              style: context.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppConstants.spacingSm),
            Text(
              'Check your connection and try again, or open it in your browser.',
              style: context.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            if (detail != null) ...[
              const SizedBox(height: AppConstants.spacingSm),
              Text(
                detail!,
                style: context.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant.withValues(alpha: 0.7),
                ),
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            const SizedBox(height: AppConstants.spacingLg),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
            const SizedBox(height: AppConstants.spacingSm),
            TextButton.icon(
              onPressed: onOpenExternally,
              icon: const Icon(Icons.open_in_new_rounded),
              label: const Text('Open in browser'),
            ),
          ],
        ),
      ),
    );
  }
}
