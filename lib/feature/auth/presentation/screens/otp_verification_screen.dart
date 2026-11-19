import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:course_fisher/config/router/app_routes.dart';
import 'package:course_fisher/core/index.dart';
import 'package:course_fisher/feature/auth/cubit/index.dart';
import 'package:course_fisher/feature/auth/models/index.dart';

import '../widgets/index.dart';

/// The 6-digit code screen shown after sign-up and password-reset.
///
///  * Sign-up: verifies the code, signs the user in, and the router routes Home.
///  * Password reset: hands the code to the reset-password screen (there's no
///    standalone verify endpoint — the code is checked when the password is set).
class OtpVerificationScreen extends StatelessWidget {
  const OtpVerificationScreen({super.key, required this.args});

  final OtpVerificationArgs args;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<OtpVerificationCubit>(
      create: (_) =>
          locator<OtpVerificationCubit>(param1: args)..sendInitialCode(),
      child: _OtpView(purpose: args.purpose, email: args.email),
    );
  }
}

class _OtpView extends StatefulWidget {
  const _OtpView({required this.purpose, required this.email});

  final OtpPurpose purpose;
  final String email;

  @override
  State<_OtpView> createState() => _OtpViewState();
}

class _OtpViewState extends State<_OtpView> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  /// Primary action once the 6 digits are in. Sign-up verifies via the cubit;
  /// password-reset carries the code to the reset-password screen.
  void _submit() {
    final code = _controller.text;
    if (code.length != OtpVerificationCubit.otpLength) return;
    context.unfocus();

    switch (widget.purpose) {
      case OtpPurpose.signup:
        context.read<OtpVerificationCubit>().verify(code);
      case OtpPurpose.passwordReset:
        context.pushNamed(
          AppRoutes.resetPassword,
          extra: ResetPasswordArgs(email: widget.email, otp: code),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<OtpVerificationCubit, OtpVerificationState>(
      listenWhen: (previous, current) =>
          previous.status != current.status ||
          previous.failure != current.failure,
      listener: (context, state) {
        final failure = state.failure;
        if (failure != null) {
          // Friendly copy for the documented OTP codes; fall back otherwise.
          final message =
              otpRejectionMessage(failure) ?? failure.displayMessage;
          context.showSnackBar(message, isError: true);
          // A failed *verify* wipes the code for a clean retry; a failed *send*
          // leaves whatever the user has already typed untouched.
          if (state.status.isFailure) {
            _controller.clear();
            _focusNode.requestFocus();
          }
        }
        // Success → AuthCubit flips to authenticated and the router routes Home.
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => context.pop(),
          ),
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: 24.w),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: 4.h),
                const AuthBrandHeader(),
                SizedBox(height: 32.h),
                _Headline(purpose: widget.purpose, email: widget.email),
                SizedBox(height: 28.h),
                OtpInputField(
                  controller: _controller,
                  focusNode: _focusNode,
                  length: OtpVerificationCubit.otpLength,
                  // Auto-submit for sign-up (a verify call); reset waits for the
                  // explicit "Continue" tap so the code isn't lost on a mistype.
                  onCompleted: widget.purpose == OtpPurpose.signup
                      ? (_) => _submit()
                      : null,
                ),
                SizedBox(height: 24.h),
                _SubmitButton(
                  controller: _controller,
                  label: widget.purpose.ctaLabel,
                  onSubmit: _submit,
                ),
                SizedBox(height: 14.h),
                const _ResendButton(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Headline extends StatelessWidget {
  const _Headline({required this.purpose, required this.email});

  final OtpPurpose purpose;
  final String email;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = context.textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          purpose.title,
          style: textTheme.headlineSmall?.copyWith(
            color: colors.onSurface,
            fontWeight: FontWeight.w800,
            height: 1.1,
            letterSpacing: -0.4,
          ),
        ),
        SizedBox(height: 8.h),
        // Lead sentence with the email highlighted so the user can sanity-check
        // where the code went.
        Text.rich(
          TextSpan(
            style: textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.5,
            ),
            children: [
              TextSpan(text: '${purpose.lead} '),
              TextSpan(
                text: email,
                style: TextStyle(
                  color: colors.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const TextSpan(text: '.'),
            ],
          ),
        ),
      ],
    );
  }
}

/// Enables only once the code is complete; shows a spinner while verifying.
class _SubmitButton extends StatelessWidget {
  const _SubmitButton({
    required this.controller,
    required this.label,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final String label;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<OtpVerificationCubit, OtpVerificationState>(
      buildWhen: (p, c) => p.status != c.status,
      builder: (context, state) {
        return ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            final complete =
                value.text.length == OtpVerificationCubit.otpLength;
            return AuthPrimaryButton(
              label: label,
              isLoading: state.status.isSubmitting,
              onPressed: complete ? onSubmit : null,
            );
          },
        );
      },
    );
  }
}

/// While the 30-second cooldown runs, shows a left-aligned countdown; once it
/// elapses it becomes a left-aligned "Resend code" text button in the app's
/// primary colour. Tapping it requests a fresh code and restarts the countdown.
class _ResendButton extends StatelessWidget {
  const _ResendButton();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = context.textTheme;

    return BlocBuilder<OtpVerificationCubit, OtpVerificationState>(
      buildWhen: (p, c) =>
          p.isSending != c.isSending || p.resendSeconds != c.resendSeconds,
      builder: (context, state) {
        return Align(
          alignment: Alignment.centerLeft,
          child: state.resendSeconds > 0
              ? Text(
                  'Resend code in ${state.resendSeconds}s',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                )
              : TextButton(
                  // Disabled during the brief in-flight send, primary otherwise.
                  onPressed: state.canResend
                      ? () => context.read<OtpVerificationCubit>().resend()
                      : null,
                  style: TextButton.styleFrom(
                    foregroundColor: colors.primary,
                    disabledForegroundColor: colors.onSurfaceVariant.withValues(
                      alpha: 0.6,
                    ),
                    padding: EdgeInsets.zero,
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    'Resend code',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
        );
      },
    );
  }
}
