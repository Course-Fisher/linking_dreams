import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/index.dart';

enum ImageRenderType { raster, vector }

enum ImageSourceType { asset, network, file, base64 }

/// Project-wide default corner rounding for every [AdaptiveImage]. Keeps image
/// corners uniform across the app; driven by [AppConstants.radiusImage] (the
/// single knob for media corners) so changing that one value reshapes every
/// thumbnail/banner. Pass `BorderRadius.zero` for sharp corners.
const BorderRadiusGeometry kAdaptiveImageBorderRadius = BorderRadius.all(
  Radius.circular(AppConstants.radiusImage),
);

/// Project-wide default fade-in for newly decoded [AdaptiveImage] raster frames,
/// so every image reveals with the same subtle animation. Synchronously loaded
/// frames (e.g. bundled assets) are shown instantly, without a fade.
const Duration kAdaptiveImageFadeInDuration = Duration(milliseconds: 200);

class AdaptiveImage extends StatelessWidget {
  const AdaptiveImage({
    super.key,
    this.imageUrl,
    this.packageName,
    this.sourceType,
    this.renderType,
    this.httpHeaders,
    this.cacheKey,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.repeat = ImageRepeat.noRepeat,
    this.matchTextDirection = false,
    this.constraints,
    this.color,
    this.blendMode,
    this.borderRadius = kAdaptiveImageBorderRadius,
    this.border,
    this.backgroundColor,
    this.boxShadow,
    this.padding,
    this.shape = BoxShape.rectangle,
    this.clipBehavior = Clip.antiAlias,
    this.resizeForDisplay = true,
    this.cacheWidth,
    this.cacheHeight,
    this.placeholderAsset,
    this.icon,
    this.placeholderBuilder,
    this.errorBuilder,
    this.loadingBuilder,
    this.showLoadingIndicator = true,
    this.loadingIndicatorColor,
    this.semanticLabel,
    this.excludeFromSemantics = false,
    this.onTap,
    this.fadeInDuration = kAdaptiveImageFadeInDuration,
  });

  final String? imageUrl;
  final String? packageName;
  final ImageSourceType? sourceType;
  final ImageRenderType? renderType;
  final Map<String, String>? httpHeaders;
  final String? cacheKey;
  final double? width;
  final double? height;
  final BoxFit fit;
  final AlignmentGeometry alignment;
  final ImageRepeat repeat;
  final bool matchTextDirection;
  final BoxConstraints? constraints;
  final Color? color;
  final BlendMode? blendMode;
  final BorderRadiusGeometry? borderRadius;
  final BoxBorder? border;
  final Color? backgroundColor;
  final List<BoxShadow>? boxShadow;
  final EdgeInsetsGeometry? padding;
  final BoxShape shape;
  final Clip clipBehavior;
  final bool resizeForDisplay;
  final int? cacheWidth;
  final int? cacheHeight;
  final String? placeholderAsset;
  final IconData? icon;
  final WidgetBuilder? placeholderBuilder;
  final Widget Function(BuildContext context, Object error)? errorBuilder;
  final WidgetBuilder? loadingBuilder;
  final bool showLoadingIndicator;
  final Color? loadingIndicatorColor;
  final String? semanticLabel;
  final bool excludeFromSemantics;
  final VoidCallback? onTap;
  final Duration fadeInDuration;

  @override
  Widget build(BuildContext context) {
    final url = imageUrl;
    final Widget content = (url == null || url.isEmpty)
        ? _buildEmpty(context)
        : _buildForSource(context, url);
    return _decorate(context, content);
  }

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
          placeholderBuilder: (loadingBuilder != null || showLoadingIndicator)
              ? _buildLoading
              : null,
        );
      }
      return SvgPicture(
        vectorLoaderFor(
          url,
          sourceType: source,
          packageName: packageName,
          headers: httpHeaders,
        ),
        width: width,
        height: height,
        fit: fit,
        alignment: alignment,
        matchTextDirection: matchTextDirection,
        colorFilter: colorFilter,
        placeholderBuilder: (loadingBuilder != null || showLoadingIndicator)
            ? _buildLoading
            : null,
      );
    } catch (e, s) {
      AppLogger.e(
        'AdaptiveImage: vector load failed for "$url"',
        error: e,
        stackTrace: s,
      );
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
      AppLogger.e(
        'AdaptiveImage: raster load failed for "$url"',
        error: e,
        stackTrace: s,
      );
      return _buildError(context, e);
    }
  }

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

  double get _glyphSize {
    final bound = [width, height]
        .whereType<double>()
        .where((d) => d.isFinite)
        .fold<double?>(null, (min, d) => min == null ? d : (d < min ? d : min));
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

  Widget _decorate(BuildContext context, Widget child) {
    var result = child;

    if (width != null || height != null) {
      result = SizedBox(width: width, height: height, child: result);
    }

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
        decoration: hasBackground
            ? BoxDecoration(
                color: backgroundColor,
                boxShadow: boxShadow,
                shape: shape,
                borderRadius: radius,
              )
            : null,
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

  static ImageRenderType resolveRenderType(String url) {
    if (url.endsWith('.svg')) return ImageRenderType.vector;
    if (url.startsWith('data:image/svg')) return ImageRenderType.vector;
    return ImageRenderType.raster;
  }

  static ImageSourceType resolveSourceType(String url) {
    if (url.startsWith('data:') || _isBase64(url)) {
      return ImageSourceType.base64;
    }
    if (url.startsWith('http')) return ImageSourceType.network;
    if (url.startsWith('assets')) return ImageSourceType.asset;
    return ImageSourceType.file;
  }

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
    if (str.contains('/') || str.contains('.') || str.contains(' ')) {
      return false;
    }
    final test = str.replaceAll(RegExp(r'\s'), '');
    return test.length >= 8 &&
        test.length % 4 == 0 &&
        RegExp(r'^[A-Za-z0-9+/=]+$').hasMatch(test);
  }
}
