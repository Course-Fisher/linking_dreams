import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:linking_dreams/config/router/app_routes.dart';
import 'package:linking_dreams/core/index.dart';
import 'package:linking_dreams/feature/auth/cubit/index.dart';
import 'package:linking_dreams/feature/auth/models/index.dart';

import '../widgets/index.dart';

/// Last step of the forgot-password flow: set a new password. Submitting sends
/// `{ email, otp, password }` — the OTP is verified here, in the same call. On
/// success the user is signed in and the router routes Home; if the code was
/// wrong/expired we bounce back to the OTP screen to re-enter or resend.
class ResetPasswordScreen extends StatelessWidget {
  const ResetPasswordScreen({super.key, required this.args});

  final ResetPasswordArgs args;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<ResetPasswordCubit>(
      create: (_) => locator<ResetPasswordCubit>(param1: args),
      child: const _ResetPasswordView(),
    );
  }
}

class _ResetPasswordView extends StatefulWidget {
  const _ResetPasswordView();

  @override
  State<_ResetPasswordView> createState() => _ResetPasswordViewState();
}

class _ResetPasswordViewState extends State<_ResetPasswordView> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _submit() {
    context.unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    context.read<ResetPasswordCubit>().submit(_passwordController.text);
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<ResetPasswordCubit, ResetPasswordState>(
      listenWhen: (previous, current) =>
          previous.status != current.status ||
          previous.failure != current.failure,
      listener: (context, state) {
        if (state.status.isSuccess) {
          if (state.needsManualLogin) {
            // Password changed but auto sign-in didn't take — send to login.
            context.showSnackBarThen(
              'Password updated. Please log in with your new password.',
              action: () => context.goNamed(AppRoutes.login),
            );
          }
          // Otherwise the user is signed in and the router routes Home.
          return;
        }

        final failure = state.failure;
        if (failure == null) return;

        final otpMessage = otpRejectionMessage(failure);
        if (otpMessage != null) {
          // Bad/expired code → go back to the OTP screen to fix or resend it.
          context.showSnackBarThen(
            otpMessage,
            isError: true,
            action: () {
              if (context.canPop()) context.pop();
            },
          );
        } else {
          context.showSnackBar(failure.displayMessage, isError: true);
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
                SizedBox(height: 32.h),
                const AuthHeadline(
                  title: 'Set a new password',
                  subtitle:
                      'Create a new password for your account. Make it at least 8 characters.',
                ),
                SizedBox(height: 28.h),
                Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      CustomTextField(
                        controller: _passwordController,
                        labelText: 'New password',
                        hintText: 'At least 8 characters',
                        isPassword: true,
                        textInputAction: TextInputAction.next,
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        validator: (value) {
                          final password = value ?? '';
                          if (password.isEmpty) return 'Create a password';
                          if (password.length < 8) {
                            return 'Password must be at least 8 characters';
                          }
                          return null;
                        },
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
                SizedBox(height: 24.h),
                BlocBuilder<ResetPasswordCubit, ResetPasswordState>(
                  buildWhen: (p, c) => p.status != c.status,
                  builder: (context, state) => AuthPrimaryButton(
                    label: 'Reset password',
                    isLoading: state.status.isSubmitting,
                    onPressed: _submit,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
