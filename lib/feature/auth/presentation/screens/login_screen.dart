import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:course_fisher/config/router/app_routes.dart';
import 'package:course_fisher/core/index.dart';
import 'package:course_fisher/feature/auth/cubit/index.dart';
import 'package:course_fisher/feature/auth/models/index.dart';

import '../widgets/index.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider<LoginCubit>(
      create: (_) => locator<LoginCubit>(),
      child: const _LoginView(),
    );
  }
}

class _LoginView extends StatefulWidget {
  const _LoginView();

  @override
  State<_LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<_LoginView> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _rememberMe = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submit() {
    context.unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    context.read<LoginCubit>().signInWithEmail(
      email: _emailController.text,
      password: _passwordController.text,
      rememberMe: _rememberMe,
    );
  }

  void _skip() {
    // Login is optional: enter the app as a guest. The auth guard lets guests
    // browse, and they can still sign in later from Profile.
    locator<AuthCubit>().continueAsGuest();
    context.goNamed(AppRoutes.home);
  }

  @override
  Widget build(BuildContext context) {
    final keyboardOpen = context.isKeyboardOpen;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final topInset = MediaQuery.paddingOf(context).top;

    final heroHeight = keyboardOpen
        ? (screenHeight * 0.24).clamp(188.0, 240.0)
        : (screenHeight * 0.36).clamp(200.0, 260.0);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        // Icons contrast with the (theme-tinted) hero.
        statusBarIconBrightness: context.isDarkTheme
            ? Brightness.light
            : Brightness.dark, // Android
        statusBarBrightness: context.isDarkTheme
            ? Brightness.dark
            : Brightness.light, // iOS
      ),
      // Success routing is handled centrally by the router's auth guard — we
      // only surface failures here.
      child: BlocListener<LoginCubit, LoginState>(
        listenWhen: (previous, current) => previous.status != current.status,
        listener: (context, state) {
          if (!state.status.isFailure || state.failure == null) return;
          if (state.emailNeedsVerification) {
            // Account exists but the email isn't verified — send them to the OTP
            // screen (it resends a fresh code) to finish verification.
            context.showSnackBarThen(
              'Please verify your email to continue.',
              action: () => context.pushNamed(
                AppRoutes.otpVerification,
                extra: OtpVerificationArgs(
                  email: _emailController.text.trim(),
                  purpose: OtpPurpose.signup,
                ),
              ),
            );
          } else {
            final failure = state.failure!;
            // 403 WORKSPACE_ACCOUNT_USE_DASHBOARD: an instructor/admin account
            // tried the student app. The server's message says where to go;
            // leave it up long enough to read.
            final workspaceAccount =
                failure is ServerFailure &&
                failure.code == 'WORKSPACE_ACCOUNT_USE_DASHBOARD';
            context.showSnackBar(
              failure.displayMessage,
              isError: true,
              duration: workspaceAccount ? const Duration(seconds: 8) : null,
            );
          }
        },
        child: Scaffold(
          // No SafeArea at the top: the hero paints full-bleed behind the
          // status bar (it insets its own content).
          body: Stack(
            children: [
              Column(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOut,
                    height: heroHeight.toDouble(),
                    width: double.infinity,
                    child: const AuthHeroIllustration(),
                  ),
                  // Idle: the form fits with slack, so it doesn't scroll.
                  // Keyboard: this area shrinks and the form scrolls to the
                  // focused field, while the hero above stays put.
                  Expanded(child: SingleChildScrollView(child: _formSection())),
                ],
              ),
              // Login is optional — Skip sits in the hero's top-right corner.
              Positioned(
                top: topInset + 8.h,
                right: 16.w,
                child: _SkipButton(onTap: _skip),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _formSection() {
    final colors = context.colors;
    final textTheme = context.textTheme;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 24.w),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(height: 24.h),
            Form(
              key: _formKey,
              child: Column(
                children: [
                  CustomTextField(
                    controller: _emailController,
                    labelText: 'Email',
                    hintText: 'student@example.com',
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    prefixIcon: const Icon(Icons.mail_outline_rounded),
                    validator: _validateEmail,
                  ),
                  SizedBox(height: 14.h),
                  CustomTextField(
                    controller: _passwordController,
                    labelText: 'Password',
                    hintText: 'Enter your password',
                    isPassword: true,
                    textInputAction: TextInputAction.done,
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    validator: _validatePassword,
                    onFieldSubmitted: (_) => _submit(),
                  ),
                ],
              ),
            ),
            SizedBox(height: 4.h),
            Row(
              children: [
                SizedBox(
                  height: 24.h,
                  width: 24.w,
                  child: Checkbox(
                    value: _rememberMe,
                    onChanged: (value) =>
                        setState(() => _rememberMe = value ?? false),
                  ),
                ),
                SizedBox(width: 10.w),
                Expanded(
                  child: Text(
                    'Keep me signed in',
                    style: textTheme.bodyMedium?.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => context.pushNamed(AppRoutes.forgotPassword),
                  child: const Text('Forgot?'),
                ),
              ],
            ),
            SizedBox(height: 16.h),
            BlocBuilder<LoginCubit, LoginState>(
              buildWhen: (p, c) =>
                  p.status != c.status ||
                  p.pendingProvider != c.pendingProvider,
              builder: (context, state) => AuthPrimaryButton(
                label: 'Log in',
                // Only the email/password flow spins here — a Google sign-in
                // shows its progress on the Google tile instead.
                isLoading:
                    state.status.isSubmitting && state.pendingProvider == null,
                onPressed: _submit,
              ),
            ),
            SizedBox(height: 12.h),
            // Secondary path sits directly under Log in: learn vs. teach.
            _BecomeInstructorButton(onTap: () => openInstructorSignup(context)),
            SizedBox(height: 20.h),
            const AuthDivider(label: 'or continue with'),
            // The Google flow hands off to a native sheet, so the row is inert
            // while any sign-in is in flight — a second tap mid-flow would race
            // the first. It only fades for the email flow; when a provider is
            // pending its own tile spins, and dimming would bury that spinner.
            BlocBuilder<LoginCubit, LoginState>(
              buildWhen: (p, c) =>
                  p.status != c.status ||
                  p.pendingProvider != c.pendingProvider,
              builder: (context, state) {
                final busy = state.status.isSubmitting;
                final pending = state.pendingProvider;
                return IgnorePointer(
                  ignoring: busy,
                  child: AnimatedOpacity(
                    opacity: busy && pending == null ? 0.4 : 1,
                    duration: const Duration(milliseconds: 150),
                    child: SocialSignInRow(
                      loadingProvider: busy
                          ? SocialProvider.fromName(pending)
                          : null,
                      onSelected: (provider) => context
                          .read<LoginCubit>()
                          .signInWithProvider(provider.name),
                    ),
                  ),
                );
              },
            ),
            SizedBox(height: 16.h),
            AuthFootnote(
              prompt: 'New to ${AppConstants.appName}?',
              actionLabel: 'Create an account',
              onPressed: () => context.pushNamed(AppRoutes.signup),
            ),
            SizedBox(height: 12.h),
          ],
        ),
      ),
    );
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Enter your email';
    if (!email.contains('@')) return 'Enter a valid email';
    return null;
  }

  String? _validatePassword(String? value) {
    final password = value ?? '';
    if (password.isEmpty) return 'Enter your password';
    if (password.length < 8) return 'Password must be at least 8 characters';
    return null;
  }
}

/// Outlined secondary CTA for people who want to teach rather than learn —
/// opens the instructor dashboard sign-up in an in-app browser.
class _BecomeInstructorButton extends StatelessWidget {
  const _BecomeInstructorButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SizedBox(
      width: double.infinity,
      height: 52.h,
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: const Icon(Icons.cast_for_education_outlined, size: 20),
        label: const Text('Become an instructor'),
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.onSurface,
          side: BorderSide(color: colors.outlineVariant, width: 1.4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppConstants.radius.r),
          ),
          textStyle: context.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

/// A subtle floating "Skip" pill shown over the hero — login is optional, so
/// this drops the user into the app as a guest.
class _SkipButton extends StatelessWidget {
  const _SkipButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.surface.withValues(alpha: 0.72),
      shape: StadiumBorder(
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.7)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 8.h),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Skip',
                style: context.textTheme.labelLarge?.copyWith(
                  color: colors.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              SizedBox(width: 4.w),
              Icon(
                Icons.arrow_forward_rounded,
                size: 16.sp,
                color: colors.onSurface,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
