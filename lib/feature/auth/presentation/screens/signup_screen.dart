import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:course_fisher/config/router/app_routes.dart';
import 'package:course_fisher/core/index.dart';
import 'package:course_fisher/feature/auth/cubit/index.dart';
import 'package:course_fisher/feature/auth/models/index.dart';

import '../widgets/index.dart';

class SignupScreen extends StatelessWidget {
  const SignupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider<SignupCubit>(
      create: (_) => locator<SignupCubit>(),
      child: const _SignupView(),
    );
  }
}

class _SignupView extends StatefulWidget {
  const _SignupView();

  @override
  State<_SignupView> createState() => _SignupViewState();
}

class _SignupViewState extends State<_SignupView> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _acceptedTerms = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _submit() {
    context.unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (!_acceptedTerms) {
      context.showSnackBar(
        'Please accept the Terms to continue.',
        isError: true,
      );
      return;
    }

    context.read<SignupCubit>().submit(
      name: _nameController.text,
      email: _emailController.text,
      password: _passwordController.text,
      phoneNumber: _phoneController.text,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = context.textTheme;

    return BlocListener<SignupCubit, SignupState>(
      listenWhen: (previous, current) => previous.status != current.status,
      listener: (context, state) {
        if (state.status.isSuccess) {
          // Account created — verify the emailed code before entering the app.
          context.pushNamed(
            AppRoutes.otpVerification,
            extra: OtpVerificationArgs(
              email: _emailController.text.trim(),
              purpose: OtpPurpose.signup,
            ),
          );
        } else if (state.status.isFailure && state.failure != null) {
          final failure = state.failure!;
          // 409 EMAIL_ALREADY_REGISTERED: the account exists, so point the
          // student at sign-in instead of leaving them on a dead form.
          final alreadyRegistered =
              failure is ServerFailure &&
              failure.code == 'EMAIL_ALREADY_REGISTERED';
          context.showSnackBar(
            failure.displayMessage,
            isError: true,
            duration: alreadyRegistered ? const Duration(seconds: 6) : null,
            actionLabel: alreadyRegistered ? 'Sign in' : null,
            onAction: alreadyRegistered
                ? () => context.goNamed(AppRoutes.login)
                : null,
          );
        }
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
                SizedBox(height: 28.h),
                const AuthHeadline(
                  title: 'Create your student account',
                  subtitle:
                      'Join ${AppConstants.appName} to enroll in courses, take quizzes and earn certificates.',
                ),
                SizedBox(height: 24.h),
                Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      CustomTextField(
                        controller: _nameController,
                        labelText: 'Full name',
                        hintText: 'Asha Sharma',
                        keyboardType: TextInputType.name,
                        textInputAction: TextInputAction.next,
                        prefixIcon: const Icon(Icons.person_outline_rounded),
                        validator: (value) => (value?.trim().isEmpty ?? true)
                            ? 'Enter your name'
                            : null,
                      ),
                      SizedBox(height: 16.h),
                      CustomTextField(
                        controller: _emailController,
                        labelText: 'Email',
                        hintText: 'student@example.com',
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        prefixIcon: const Icon(Icons.mail_outline_rounded),
                        validator: _validateEmail,
                      ),
                      SizedBox(height: 16.h),
                      CustomTextField(
                        controller: _phoneController,
                        labelText: 'Phone number (optional)',
                        hintText: '+9779800000000',
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.next,
                        prefixIcon: const Icon(Icons.phone_outlined),
                        validator: _validatePhone,
                      ),
                      SizedBox(height: 16.h),
                      CustomTextField(
                        controller: _passwordController,
                        labelText: 'Password',
                        hintText: 'At least 8 characters',
                        isPassword: true,
                        textInputAction: TextInputAction.next,
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        validator: _validatePassword,
                      ),
                      SizedBox(height: 16.h),
                      CustomTextField(
                        controller: _confirmController,
                        labelText: 'Confirm password',
                        hintText: 'Re-enter your password',
                        isPassword: true,
                        textInputAction: TextInputAction.done,
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        validator: (value) =>
                            (value ?? '') != _passwordController.text
                            ? 'Passwords do not match'
                            : null,
                        onFieldSubmitted: (_) => _submit(),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 6.h),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      height: 24.h,
                      width: 24.w,
                      child: Checkbox(
                        value: _acceptedTerms,
                        onChanged: (value) =>
                            setState(() => _acceptedTerms = value ?? false),
                      ),
                    ),
                    SizedBox(width: 10.w),
                    Expanded(
                      child: Text(
                        'I agree to the Terms of Service and Privacy Policy.',
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 18.h),
                BlocBuilder<SignupCubit, SignupState>(
                  buildWhen: (p, c) => p.status != c.status,
                  builder: (context, state) => AuthPrimaryButton(
                    label: 'Create account',
                    isLoading: state.status.isSubmitting,
                    onPressed: _submit,
                  ),
                ),
                SizedBox(height: 16.h),
                AuthFootnote(
                  prompt: 'Already have an account? ',
                  actionLabel: 'Log in',
                  onPressed: () => context.pop(),
                ),
                SizedBox(height: 16.h),
              ],
            ),
          ),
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
    if (password.isEmpty) return 'Create a password';
    if (password.length < 8) return 'Password must be at least 8 characters';
    return null;
  }

  String? _validatePhone(String? value) {
    final phone = value?.trim() ?? '';
    if (phone.isEmpty) return null; // optional
    if (phone.length > 32) return 'Phone number is too long';
    return null;
  }
}
