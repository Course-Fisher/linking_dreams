import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/utils/logger.dart';

/// Whether the bytes are a bitmap ([raster]) or an SVG ([vector]).
enum ImageRenderType { raster, vector }

/// Where the image bytes come from. Auto-detected from the string, but can be
/// forced via [AdaptiveImage.sourceType] when detection can't be trusted.
enum ImageSourceType { asset, network, file, base64 }

/// A single, do-everything image widget for the app.
///
/// It renders *any* image from *any* source with one API:
/// * sources — asset, network (cached), device file, or base64/data-URI
/// * formats — bitmaps (png/jpg/webp…) and SVG vectors
/// * fallbacks — an empty/failed/loading state is always shown, never a crash
///
/// The common knobs (size, fit, colour) have sensible defaults; the rest — clip,
/// border, decoration, headers, custom placeholder/error/loading builders, tap,
/// semantics, decode sizing — are all opt-in.
///
/// ```dart
/// AdaptiveImage(imageUrl: user.avatar)                    // simplest
/// AdaptiveImage(                                          // fully dressed
///   imageUrl: url,
///   width: 64, height: 64,
///   shape: BoxShape.circle,
///   border: Border.all(color: Colors.white, width: 2),
///   httpHeaders: {'Authorization': token},
///   errorBuilder: (context, error) => const Icon(Icons.person),
/// )
/// ```
class AdaptiveImage extends StatelessWidget {
  const AdaptiveImage({
    super.key,
    this.imageUrl,
    // Source
    this.packageName,
    this.sourceType,
    this.renderType,
    this.httpHeaders,
    this.cacheKey,
    // Layout
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.repeat = ImageRepeat.noRepeat,
    this.matchTextDirection = false,
    this.constraints,
    // Colour
    this.color,
    this.blendMode,
    // Decoration & clipping
    this.borderRadius,
    this.border,
    this.backgroundColor,
    this.boxShadow,
    this.padding,
    this.shape = BoxShape.rectangle,
    this.clipBehavior = Clip.antiAlias,
    // Decode sizing
    this.resizeForDisplay = true,
    this.cacheWidth,
    this.cacheHeight,
    // Fallbacks
    this.placeholderAsset,
    this.icon,
    this.placeholderBuilder,
    this.errorBuilder,
    this.loadingBuilder,
    this.showLoadingIndicator = true,
    this.loadingIndicatorColor,
    // Semantics & interaction
    this.semanticLabel,
    this.excludeFromSemantics = false,
    this.onTap,
    // Animation
    this.fadeInDuration = Duration.zero,
  });

  // ── Source ────────────────────────────────────────────────────────────────

  /// The image reference: an asset path, http(s) URL, file path, base64 string
  /// or `data:` URI. When null/empty the widget renders [icon] or a placeholder.
  final String? imageUrl;

  /// Package that owns an asset image (for assets shipped inside a package).
  final String? packageName;

  /// Force the source instead of auto-detecting it from [imageUrl].
  final ImageSourceType? sourceType;

  /// Force raster vs. vector instead of inferring it from the `.svg` extension.
  final ImageRenderType? renderType;

  /// Extra HTTP headers for network sources (e.g. auth). Applies to both raster
  /// and SVG network loads.
  final Map<String, String>? httpHeaders;

  /// Custom cache key for network raster images (defaults to the URL).
  final String? cacheKey;

  // ── Layout ──────────────────────────────────────────────────────────────

  final double? width;
  final double? height;
  final BoxFit fit;
  final AlignmentGeometry alignment;
  final ImageRepeat repeat;
  final bool matchTextDirection;
  final BoxConstraints? constraints;

  // ── Colour ──────────────────────────────────────────────────────────────

  /// Tints the image. For icons/monochrome glyphs this recolours the artwork.
  final Color? color;

  /// Blend mode paired with [color]; defaults to [BlendMode.srcIn] (tint).
  final BlendMode? blendMode;

  // ── Decoration & clipping ────────────────────────────────────────────────

  final BorderRadiusGeometry? borderRadius;
  final BoxBorder? border;
  final Color? backgroundColor;
  final List<BoxShadow>? boxShadow;
  final EdgeInsetsGeometry? padding;

  /// Use [BoxShape.circle] for avatars. Ignored when [borderRadius] is set.
  final BoxShape shape;
  final Clip clipBehavior;

  // ── Decode sizing ────────────────────────────────────────────────────────

  /// Decode bitmaps at display size (× devicePixelRatio) instead of full source
  /// resolution — a large GPU-memory/raster win, especially in lists. Set false
  /// to decode at native resolution.
  final bool resizeForDisplay;

  /// Explicit decode dimensions; override [resizeForDisplay]'s automatic sizing.
  final int? cacheWidth;
  final int? cacheHeight;

  // ── Fallbacks ────────────────────────────────────────────────────────────

  /// Asset shown for the empty/error state. When null a built-in themed
  /// placeholder is drawn, so the widget needs no bundled asset to work.
  final String? placeholderAsset;

  /// Rendered (as an [Icon]) instead of a placeholder when [imageUrl] is empty.
  final IconData? icon;

  /// Custom widget for the empty/no-source state (wins over [icon]/placeholder).
  final WidgetBuilder? placeholderBuilder;

  /// Custom widget for a failed load (wins over the placeholder).
  final Widget Function(BuildContext context, Object error)? errorBuilder;

  /// Custom widget shown while a raster/vector network image loads.
  final WidgetBuilder? loadingBuilder;

  /// Show the default spinner while loading (when no [loadingBuilder] is given).
  final bool showLoadingIndicator;
  final Color? loadingIndicatorColor;

  // ── Semantics & interaction ──────────────────────────────────────────────

  final String? semanticLabel;
  final bool excludeFromSemantics;

  /// Wraps the image in a tap target when set.
  final VoidCallback? onTap;

  // ── Animation ────────────────────────────────────────────────────────────

  /// Fade newly-decoded raster frames in over this duration (0 = no fade).
  final Duration fadeInDuration;

  @override
  Widget build(BuildContext context) {
    final url = imageUrl;
    final Widget content = (url == null || url.isEmpty)
        ? _buildEmpty(context)
        : _buildForSource(context, url);
    return _decorate(context, content);
  }

  // ── Rendering ────────────────────────────────────────────────────────────

  Widget _buildForSource(BuildContext context, String url) {
    final render = renderType ?? resolveRenderType(url);
    return render == ImageRenderType.vector
        ? _buildVector(context, url)
        : _buildRaster(context, url);
  }

  Widget _buildVector(BuildContext context, String url) {
    try {
      final colorFilter = color != null
          ? ColorFilter.mode(color!, blendMode ?? BlendMode.srcIn)
          : null;
      final source = sourceType ?? resolveSourceType(url);

      // The asset ctor understands packages/tree-shaking, so prefer it.
      if (source == ImageSourceType.asset) {
        return SvgPicture.asset(
          url,
          package: packageName,
          width: width,
          height: height,
          fit: fit,
          alignment: alignment,
          matchTextDirection: matchTextDirection,
          colorFilter: colorFilter,
          placeholderBuilder:
              (loadingBuilder != null || showLoadingIndicator)
                  ? _buildLoading
                  : null,
        );
      }
      return SvgPicture(
        vectorLoaderFor(url,
            sourceType: source, packageName: packageName, headers: httpHeaders),
        width: width,
        height: height,
        fit: fit,
        alignment: alignment,
        matchTextDirection: matchTextDirection,
        colorFilter: colorFilter,
        placeholderBuilder:
            (loadingBuilder != null || showLoadingIndicator)
                ? _buildLoading
                : null,
      );
    } catch (e, s) {
      AppLogger.e('AdaptiveImage: vector load failed for "$url"',
          error: e, stackTrace: s);
      return _buildError(context, e);
    }
  }

  Widget _buildRaster(BuildContext context, String url) {
    try {
      final provider = rasterProviderFor(
        url,
        sourceType: sourceType ?? resolveSourceType(url),
        packageName: packageName,
        headers: httpHeaders,
        cacheKey: cacheKey,
      );
      final decode = _decodeSize(context);
      // Image(image:) has no cacheWidth/Height, so bake the display-size decode
      // into the provider (ResizeImage is a no-op when both are null).
      final sized = ResizeImage.resizeIfNeeded(
        decode.cacheWidth,
        decode.cacheHeight,
        provider,
      );

      return Image(
        image: sized,
        width: width,
        height: height,
        fit: fit,
        alignment: alignment,
        repeat: repeat,
        matchTextDirection: matchTextDirection,
        color: color,
        colorBlendMode: color != null ? (blendMode ?? BlendMode.srcIn) : null,
        semanticLabel: semanticLabel,
        excludeFromSemantics: excludeFromSemantics || semanticLabel == null,
        gaplessPlayback: true,
        frameBuilder: fadeInDuration > Duration.zero ? _fadeFrame : null,
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : _buildLoading(context),
        errorBuilder: (context, error, _) => _buildError(context, error),
      );
    } catch (e, s) {
      AppLogger.e('AdaptiveImage: raster load failed for "$url"',
          error: e, stackTrace: s);
      return _buildError(context, e);
    }
  }

  /// Decode the bitmap at display size instead of full source resolution. Only
  /// the larger single dimension is set so the aspect ratio is preserved;
  /// explicit [cacheWidth]/[cacheHeight] win, and null means "decode as-is".
  ({int? cacheWidth, int? cacheHeight}) _decodeSize(BuildContext context) {
    if (cacheWidth != null || cacheHeight != null) {
      return (cacheWidth: cacheWidth, cacheHeight: cacheHeight);
    }
    if (!resizeForDisplay) return (cacheWidth: null, cacheHeight: null);

    final dpr = MediaQuery.devicePixelRatioOf(context);
    final w = width;
    final h = height;
    if (w != null && w.isFinite && w > 0 && (h == null || w >= h)) {
      return (cacheWidth: (w * dpr).round(), cacheHeight: null);
    }
    if (h != null && h.isFinite && h > 0) {
      return (cacheWidth: null, cacheHeight: (h * dpr).round());
    }
    return (cacheWidth: null, cacheHeight: null);
  }

  Widget _fadeFrame(
    BuildContext context,
    Widget child,
    int? frame,
    bool wasSynchronouslyLoaded,
  ) {
    if (wasSynchronouslyLoaded) return child;
    return AnimatedOpacity(
      opacity: frame == null ? 0 : 1,
      duration: fadeInDuration,
      curve: Curves.easeOut,
      child: child,
    );
  }

  // ── Fallback states ──────────────────────────────────────────────────────

  Widget _buildEmpty(BuildContext context) {
    if (placeholderBuilder != null) return placeholderBuilder!(context);
    if (icon != null) {
      return Icon(icon, color: color, size: height ?? width);
    }
    return _buildDefaultPlaceholder(context);
  }

  Widget _buildError(BuildContext context, Object error) {
    if (errorBuilder != null) return errorBuilder!(context, error);
    if (placeholderBuilder != null) return placeholderBuilder!(context);
    return _buildDefaultPlaceholder(context);
  }

  Widget _buildDefaultPlaceholder(BuildContext context) {
    if (placeholderAsset != null) {
      return Image.asset(
        placeholderAsset!,
        width: width,
        height: height,
        fit: fit,
        color: color,
      );
    }
    // Self-contained fallback: a neutral tile with a broken-image glyph, so the
    // widget works out of the box without any bundled placeholder asset.
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: width,
      height: height,
      color: scheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(
        Icons.image_not_supported_outlined,
        color: scheme.onSurfaceVariant,
        size: _glyphSize,
      ),
    );
  }

  /// A glyph sized to the tile but clamped so it stays legible and never
  /// overflows small thumbnails.
  double get _glyphSize {
    final bound = [
      width,
      height,
    ].whereType<double>().where((d) => d.isFinite).fold<double?>(
          null,
          (min, d) => min == null ? d : (d < min ? d : min),
        );
    if (bound == null) return 24;
    return (bound * 0.4).clamp(16.0, 48.0);
  }

  Widget _buildLoading(BuildContext context) {
    if (loadingBuilder != null) return loadingBuilder!(context);
    if (!showLoadingIndicator) return const SizedBox.shrink();
    return Center(
      child: SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(
          strokeWidth: 2.0,
          color: loadingIndicatorColor,
        ),
      ),
    );
  }

  // ── Outer decoration / clip / gesture / semantics ────────────────────────

  Widget _decorate(BuildContext context, Widget child) {
    var result = child;

    // Pin the footprint to the requested size so *every* branch — a real image,
    // a spinner, or an unsized custom placeholder (e.g. avatar initials) — fills
    // the same box. Only applied when a size is asked for; list thumbnails that
    // size from their parent are left untouched.
    if (width != null || height != null) {
      result = SizedBox(width: width, height: height, child: result);
    }

    // Clip to the shape so the artwork respects the rounded/circular bounds.
    if (shape == BoxShape.circle) {
      result = ClipOval(clipBehavior: clipBehavior, child: result);
    } else if (borderRadius != null) {
      result = ClipRRect(
        borderRadius: borderRadius!,
        clipBehavior: clipBehavior,
        child: result,
      );
    }

    final radius = shape == BoxShape.circle ? null : borderRadius;
    final hasBackground = backgroundColor != null || boxShadow != null;
    if (hasBackground || border != null) {
      result = Container(
        // Background colour + shadow paint *behind* the image…
        decoration: hasBackground
            ? BoxDecoration(
                color: backgroundColor,
                boxShadow: boxShadow,
                shape: shape,
                borderRadius: radius,
              )
            : null,
        // …and the border paints *on top*, so a clipped shape never eats it.
        foregroundDecoration: border != null
            ? BoxDecoration(border: border, shape: shape, borderRadius: radius)
            : null,
        child: result,
      );
    }

    if (constraints != null) {
      result = ConstrainedBox(constraints: constraints!, child: result);
    }
    if (padding != null) {
      result = Padding(padding: padding!, child: result);
    }
    if (onTap != null) {
      result = GestureDetector(onTap: onTap, child: result);
    }
    if (semanticLabel != null && !excludeFromSemantics) {
      result = Semantics(label: semanticLabel, image: true, child: result);
    }
    return result;
  }

  // ── Static source resolution (reusable from outside) ─────────────────────

  /// Vector when the reference ends in `.svg` (or is a data-URI declaring svg).
  static ImageRenderType resolveRenderType(String url) {
    if (url.endsWith('.svg')) return ImageRenderType.vector;
    if (url.startsWith('data:image/svg')) return ImageRenderType.vector;
    return ImageRenderType.raster;
  }

  /// Classifies where the bytes live. `data:`/base64 → network(http) → asset →
  /// file. Prefer passing [AdaptiveImage.sourceType] when the string is
  /// ambiguous (e.g. a bare base64 blob).
  static ImageSourceType resolveSourceType(String url) {
    if (url.startsWith('data:') || _isBase64(url)) {
      return ImageSourceType.base64;
    }
    if (url.startsWith('http')) return ImageSourceType.network;
    if (url.startsWith('assets')) return ImageSourceType.asset;
    return ImageSourceType.file;
  }

  /// Builds the right [ImageProvider] for a bitmap. Exposed so callers can feed
  /// it to other widgets (DecorationImage, precacheImage, …).
  static ImageProvider rasterProviderFor(
    String url, {
    ImageSourceType? sourceType,
    String? packageName,
    Map<String, String>? headers,
    String? cacheKey,
  }) {
    switch (sourceType ?? resolveSourceType(url)) {
      case ImageSourceType.asset:
        return AssetImage(url, package: packageName);
      case ImageSourceType.network:
        return CachedNetworkImageProvider(
          url,
          headers: headers,
          cacheKey: cacheKey,
        );
      case ImageSourceType.base64:
        return MemoryImage(_decodeBase64(url));
      case ImageSourceType.file:
        return FileImage(File(url));
    }
  }

  /// Builds the right SVG [BytesLoader] for a vector.
  static BytesLoader vectorLoaderFor(
    String url, {
    ImageSourceType? sourceType,
    String? packageName,
    Map<String, String>? headers,
  }) {
    switch (sourceType ?? resolveSourceType(url)) {
      case ImageSourceType.asset:
        return SvgAssetLoader(url, packageName: packageName);
      case ImageSourceType.network:
        return SvgNetworkLoader(url, headers: headers);
      case ImageSourceType.base64:
        return SvgBytesLoader(_decodeBase64(url));
      case ImageSourceType.file:
        return SvgFileLoader(File(url));
    }
  }

  static Uint8List _decodeBase64(String value) {
    var cleaned = value;
    if (cleaned.contains(',')) cleaned = cleaned.split(',').last;
    return base64Decode(cleaned);
  }

  static bool _isBase64(String str) {
    if (str.contains('base64')) return true;
    // A real asset/file path or URL contains separators; only treat a bare,
    // separator-free, 4-aligned alnum blob as base64 to avoid false positives.
    if (str.contains('/') || str.contains('.') || str.contains(' ')) {
      return false;
    }
    final test = str.replaceAll(RegExp(r'\s'), '');
    return test.length >= 8 &&
        test.length % 4 == 0 &&
        RegExp(r'^[A-Za-z0-9+/=]+$').hasMatch(test);
  }
}
