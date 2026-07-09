import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:linking_dreams/config/router/app_routes.dart';
import 'package:linking_dreams/core/index.dart';
import 'package:linking_dreams/feature/auth/models/index.dart';

import '../widgets/index.dart';

/// Collects the account email, then hands off to the OTP screen — which sends
/// the 6-digit code and verifies it. Keeping the send on the OTP screen means a
/// single, consistent "send + resend" path for both this flow and sign-up.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  void _submit() {
    context.unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    context.pushNamed(
      AppRoutes.otpVerification,
      extra: OtpVerificationArgs(
        email: _emailController.text.trim(),
        purpose: OtpPurpose.passwordReset,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
                title: 'Reset your password',
                subtitle:
                    'Enter the email tied to your account and we\'ll send you a 6-digit verification code.',
              ),
              SizedBox(height: 28.h),
              Form(
                key: _formKey,
                child: CustomTextField(
                  controller: _emailController,
                  labelText: 'Email',
                  hintText: 'student@example.com',
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.done,
                  prefixIcon: const Icon(Icons.mail_outline_rounded),
                  validator: (value) {
                    final email = value?.trim() ?? '';
                    if (email.isEmpty) return 'Enter your email';
                    if (!email.contains('@')) return 'Enter a valid email';
                    return null;
                  },
                  onFieldSubmitted: (_) => _submit(),
                ),
              ),
              SizedBox(height: 24.h),
              AuthPrimaryButton(
                label: 'Send verification code',
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
