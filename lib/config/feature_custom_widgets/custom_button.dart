import 'package:flutter/material.dart';
import 'package:course_fisher/core/constants/app_constants.dart';

enum CustomButtonVariant { filled, outlined, text }

class CustomButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final CustomButtonVariant variant;
  final bool isLoading;
  final Widget? icon;
  final bool isFullWidth;

  const CustomButton({
    super.key,
    required this.text,
    this.onPressed,
    this.variant = CustomButtonVariant.filled,
    this.isLoading = false,
    this.icon,
    this.isFullWidth = true,
  });

  const CustomButton.outlined({
    super.key,
    required this.text,
    this.onPressed,
    this.isLoading = false,
    this.icon,
    this.isFullWidth = true,
  }) : variant = CustomButtonVariant.outlined;

  const CustomButton.text({
    super.key,
    required this.text,
    this.onPressed,
    this.isLoading = false,
    this.icon,
    this.isFullWidth = true,
  }) : variant = CustomButtonVariant.text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDisabled = onPressed == null || isLoading;

    Widget buttonChild = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (isLoading) ...[
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: variant == CustomButtonVariant.filled
                  ? theme.colorScheme.onPrimary
                  : theme.colorScheme.primary,
            ),
          ),
          const SizedBox(width: AppConstants.spacingSm),
        ] else if (icon != null) ...[
          icon!,
          const SizedBox(width: AppConstants.spacingSm),
        ],
        // Flexible so an icon + a long label ellipsizes instead of overflowing
        // the button in narrow columns (cards, sheets, split rows).
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
          ),
        ),
      ],
    );

    final style = _getButtonStyle(theme);

    Widget button;
    switch (variant) {
      case CustomButtonVariant.filled:
        button = ElevatedButton(
          onPressed: isDisabled ? null : onPressed,
          style: style,
          child: buttonChild,
        );
        break;
      case CustomButtonVariant.outlined:
        button = OutlinedButton(
          onPressed: isDisabled ? null : onPressed,
          style: style,
          child: buttonChild,
        );
        break;
      case CustomButtonVariant.text:
        button = TextButton(
          onPressed: isDisabled ? null : onPressed,
          style: style,
          child: buttonChild,
        );
        break;
    }

    if (isFullWidth) {
      return SizedBox(width: double.infinity, height: 52, child: button);
    }

    return SizedBox(height: 52, child: button);
  }

  ButtonStyle _getButtonStyle(ThemeData theme) {
    final baseStyle = ButtonStyle(
      shape: WidgetStateProperty.all(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppConstants.radius),
        ),
      ),
      padding: WidgetStateProperty.all(
        const EdgeInsets.symmetric(horizontal: AppConstants.spacingLg),
      ),
      elevation: WidgetStateProperty.all(0),
    );

    switch (variant) {
      case CustomButtonVariant.filled:
        return baseStyle.copyWith(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return theme.colorScheme.primary.withValues(alpha: 0.5);
            }
            return theme.colorScheme.primary;
          }),
          foregroundColor: WidgetStateProperty.all(theme.colorScheme.onPrimary),
        );
      case CustomButtonVariant.outlined:
        return baseStyle.copyWith(
          side: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return BorderSide(
                color: theme.colorScheme.primary.withValues(alpha: 0.5),
              );
            }
            return BorderSide(color: theme.colorScheme.primary);
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return theme.colorScheme.primary.withValues(alpha: 0.5);
            }
            return theme.colorScheme.primary;
          }),
        );
      case CustomButtonVariant.text:
        return baseStyle.copyWith(
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return theme.colorScheme.primary.withValues(alpha: 0.5);
            }
            return theme.colorScheme.primary;
          }),
        );
    }
  }
}
