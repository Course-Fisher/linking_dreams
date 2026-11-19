import 'package:flutter/material.dart';

import '../../core/index.dart';
import '../theme/index.dart';
import '../utils/constants/index.dart';

void showCustomSnackbar({
  required BuildContext context,
  required String messageTitle,
  String? trailingLabel,
  EdgeInsetsGeometry? margin,
  VoidCallback? onPressedTrailing,
  Color? backgroundColor,
  Color? textColor,
  Color? trailingColor,
  double? borderRadius,
  SnackBarBehavior behavior = SnackBarBehavior.floating,
  Duration duration = const Duration(seconds: 3),
}) {
  final textTheme = context.textTheme;
  final colors = context.colors;

  ScaffoldMessenger.of(context)
    ..removeCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(borderRadius ?? AppSize.appBR_4),
        ),
        margin: margin,
        backgroundColor: backgroundColor ?? colors.onSurface,
        behavior: behavior,
        duration: duration,
        content: Row(
          children: [
            Expanded(
              child: Text(
                messageTitle,
                style: textTheme.bodyMedium
                    ?.withColor(textColor ?? colors.onInverseSurface)
                    .fw600,
              ),
            ),
            if (trailingLabel != null)
              TextButton(
                onPressed: onPressedTrailing,
                child: Text(
                  trailingLabel,
                  style: textTheme.labelLarge
                      ?.withColor(trailingColor ?? colors.inversePrimary)
                      .fw600,
                ),
              ),
          ],
        ),
      ),
    );
}
