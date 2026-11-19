import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:course_fisher/core/index.dart';

/// Shown while [AuthCubit.bootstrap] resolves the persisted session. The
/// router holds here until the auth status is known, then redirects to home or
/// login — so it's only ever visible for a moment at launch.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 76.w,
              width: 76.w,
              decoration: BoxDecoration(
                color: colors.primary,
                borderRadius: BorderRadius.circular(22.r),
                boxShadow: [
                  BoxShadow(
                    color: colors.primary.withValues(alpha: 0.30),
                    blurRadius: 24,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: Icon(
                Icons.play_lesson_rounded,
                color: colors.onPrimary,
                size: 38.sp,
              ),
            ),
            SizedBox(height: 24.h),
            Text(
              AppConstants.appName,
              style: context.textTheme.titleLarge?.copyWith(
                color: colors.onSurface,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
            SizedBox(height: 28.h),
            SizedBox(
              height: 24.w,
              width: 24.w,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: colors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
