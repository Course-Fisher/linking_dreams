import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:course_fisher/core/index.dart';

/// A polished N-box OTP entry field.
///
/// Rather than juggle N separate text fields (which fight the OS autofill and
/// make caret/backspace handling brittle), this renders **one** real, invisible
/// [TextField] behind a row of styled boxes:
///
///  * The real field carries [AutofillHints.oneTimeCode], so iOS's QuickType and
///    Android's SMS autofill drop the code straight in — the "autocomplete".
///  * The boxes are pure presentation. They reflect the field's value, so digits
///    "auto-advance" and backspace "goes back" for free, and a pasted or
///    autofilled code fans out across them instantly.
///  * A blinking caret marks the active box; [onCompleted] fires the moment the
///    last digit lands (enabling auto-submit).
///
/// Tapping anywhere on the boxes focuses the hidden field and raises the keypad.
class OtpInputField extends StatefulWidget {
  const OtpInputField({
    super.key,
    required this.controller,
    required this.focusNode,
    this.length = 6,
    this.enabled = true,
    this.autofocus = true,
    this.onCompleted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final int length;
  final bool enabled;
  final bool autofocus;

  /// Called once the field holds a full [length]-digit code.
  final ValueChanged<String>? onCompleted;

  @override
  State<OtpInputField> createState() => _OtpInputFieldState();
}

class _OtpInputFieldState extends State<OtpInputField>
    with SingleTickerProviderStateMixin {
  late final AnimationController _caret;
  String _value = '';

  @override
  void initState() {
    super.initState();
    _value = widget.controller.text;
    widget.controller.addListener(_onControllerChanged);
    widget.focusNode.addListener(_onFocusChanged);
    _caret = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 550),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    widget.focusNode.removeListener(_onFocusChanged);
    _caret.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  void _onControllerChanged() {
    final text = widget.controller.text;
    if (text == _value) return;
    setState(() => _value = text);
    if (text.length == widget.length) {
      widget.onCompleted?.call(text);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AutofillGroup(
      // Paint order: the invisible field is first (behind); the boxes sit on top
      // but ignore pointer events, so every tap falls through to focus the
      // field. Both share the same top-left origin, so the field's tap target
      // covers the whole row of boxes.
      child: Stack(
        children: [
          _HiddenOtpField(state: this),
          IgnorePointer(child: _boxes()),
        ],
      ),
    );
  }

  Widget _boxes() {
    final focused = widget.focusNode.hasFocus;
    return Row(
      children: List.generate(widget.length, (i) {
        final isLast = i == widget.length - 1;
        final filled = i < _value.length;
        // The "active" box is the next slot to be typed while focused.
        final isActive = widget.enabled && focused && i == _value.length;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: isLast ? 0 : 10.w),
            child: _OtpBox(
              char: filled ? _value[i] : '',
              isActive: isActive,
              isFilled: filled,
              caret: _caret,
              enabled: widget.enabled,
            ),
          ),
        );
      }),
    );
  }
}

/// The real, visually-hidden input. Extracted so the boxes and the field read
/// as two clearly separate layers.
class _HiddenOtpField extends StatelessWidget {
  const _HiddenOtpField({required this.state});

  final _OtpInputFieldState state;

  @override
  Widget build(BuildContext context) {
    final widget = state.widget;
    return SizedBox(
      // Match the box height so the transparent field is the tap target.
      height: 60.h,
      child: TextField(
        controller: widget.controller,
        focusNode: widget.focusNode,
        enabled: widget.enabled,
        autofocus: widget.autofocus,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.done,
        autofillHints: const [AutofillHints.oneTimeCode],
        enableSuggestions: false,
        showCursor: false,
        maxLength: widget.length,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(widget.length),
        ],
        // The boxes draw the digits and caret; the field itself is invisible.
        style: const TextStyle(color: Colors.transparent, height: 0.1),
        cursorColor: Colors.transparent,
        decoration: const InputDecoration(
          counterText: '',
          contentPadding: EdgeInsets.zero,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          disabledBorder: InputBorder.none,
        ),
      ),
    );
  }
}

class _OtpBox extends StatelessWidget {
  const _OtpBox({
    required this.char,
    required this.isActive,
    required this.isFilled,
    required this.caret,
    required this.enabled,
  });

  final String char;
  final bool isActive;
  final bool isFilled;
  final Animation<double> caret;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final Color borderColor;
    if (!enabled) {
      borderColor = colors.outlineVariant;
    } else if (isActive) {
      borderColor = colors.primary;
    } else if (isFilled) {
      borderColor = colors.primary.withValues(alpha: 0.45);
    } else {
      borderColor = colors.outlineVariant;
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
      height: 60.h,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: enabled
            ? colors.surface
            : colors.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(AppConstants.radius.r),
        border: Border.all(color: borderColor, width: isActive ? 1.8 : 1.2),
        boxShadow: isActive
            ? [
                BoxShadow(
                  color: colors.primary.withValues(alpha: 0.16),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: char.isNotEmpty
          ? Text(
              char,
              style: context.textTheme.headlineSmall?.copyWith(
                color: colors.onSurface,
                fontWeight: FontWeight.w700,
              ),
            )
          : (isActive
                ? FadeTransition(
                    opacity: caret,
                    child: Container(
                      width: 2.w,
                      height: 26.h,
                      decoration: BoxDecoration(
                        color: colors.primary,
                        borderRadius: BorderRadius.circular(2.r),
                      ),
                    ),
                  )
                : const SizedBox.shrink()),
    );
  }
}
