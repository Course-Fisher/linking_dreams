import 'package:flutter/material.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';

/// The gradient hero at the top of the Profile tab: avatar, name, email, an
/// account-type badge and an inline Edit action.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({
    super.key,
    required this.student,
    this.onEdit,
    this.onChangePhoto,
  });

  final StudentModel student;
  final VoidCallback? onEdit;

  /// Opens the photo picker. The avatar gets a small camera badge when set.
  final VoidCallback? onChangePhoto;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppConstants.spacingLg),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppConstants.radius + 12),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors.primary,
            Color.alphaBlend(
              Colors.black.withValues(alpha: 0.2),
              colors.primary,
            ),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: colors.primary.withValues(alpha: 0.3),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              _Avatar(student: student, onTap: onChangePhoto),
              const SizedBox(width: AppConstants.spacingMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      student.name.isEmpty ? 'Your name' : student.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (student.email.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        student.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                    const SizedBox(height: AppConstants.spacingSm),
                    _AccountBadge(accountType: student.accountType),
                  ],
                ),
              ),
            ],
          ),
          if (student.bio != null && student.bio!.isNotEmpty) ...[
            const SizedBox(height: AppConstants.spacingMd),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                student.bio!,
                style: context.textTheme.bodyMedium?.copyWith(
                  color: Colors.white.withValues(alpha: 0.9),
                ),
              ),
            ),
          ],
          const SizedBox(height: AppConstants.spacingMd),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: onEdit,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: BorderSide(color: Colors.white.withValues(alpha: 0.6)),
                padding: const EdgeInsets.symmetric(
                  vertical: AppConstants.spacingSm,
                ),
              ),
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Edit profile'),
            ),
          ),
        ],
      ),
    );
  }
}

/// The header's own skeleton, used only when there's genuinely nothing to show
/// — a fresh install whose session cache is empty.
///
/// It reuses the real header's gradient, padding and element sizes so the swap
/// to content is a cross-fade in place rather than a grey block popping into a
/// pink card. A plain [ShimmerBox] can't do that: its surface tones are built
/// for a light background and would fight the gradient.
class ProfileHeaderSkeleton extends StatefulWidget {
  const ProfileHeaderSkeleton({super.key});

  @override
  State<ProfileHeaderSkeleton> createState() => _ProfileHeaderSkeletonState();
}

class _ProfileHeaderSkeletonState extends State<ProfileHeaderSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppConstants.spacingLg),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppConstants.radius + 12),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors.primary,
            Color.alphaBlend(
              Colors.black.withValues(alpha: 0.2),
              colors.primary,
            ),
          ],
        ),
      ),
      child: FadeTransition(
        // A slow breath rather than a sweep — the gradient underneath already
        // carries the eye, so a second moving highlight would read as noise.
        opacity: Tween<double>(begin: 0.45, end: 0.8).animate(_controller),
        child: const Column(
          children: [
            Row(
              children: [
                _Bar(width: 64, height: 64, circle: true),
                SizedBox(width: AppConstants.spacingMd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Bar(width: 140, height: 16),
                      SizedBox(height: AppConstants.spacingSm),
                      _Bar(width: 180, height: 12),
                      SizedBox(height: AppConstants.spacingSm),
                      _Bar(width: 84, height: 20),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: AppConstants.spacingMd),
            _Bar(height: 40),
          ],
        ),
      ),
    );
  }
}

/// A translucent placeholder block sized to one of the header's real elements.
class _Bar extends StatelessWidget {
  const _Bar({this.width, required this.height, this.circle = false});

  final double? width;
  final double height;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width ?? double.infinity,
      height: height,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.3),
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : BorderRadius.circular(height / 2),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.student, this.onTap});

  final StudentModel student;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final image = _image(context);
    if (onTap == null) return image;
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          image,
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: context.colors.primary, width: 1.5),
              ),
              child: Icon(
                Icons.photo_camera_rounded,
                size: 13,
                color: context.colors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _image(BuildContext context) {
    return AdaptiveImage(
      imageUrl: student.avatarUrl,
      width: 64,
      height: 64,
      shape: BoxShape.circle,
      backgroundColor: Colors.white.withValues(alpha: 0.22),
      border: Border.all(color: Colors.white.withValues(alpha: 0.6), width: 2),
      placeholderBuilder: (context) => _initials(context),
      errorBuilder: (context, _) => _initials(context),
    );
  }

  Widget _initials(BuildContext context) {
    return Center(
      child: Text(
        student.initials,
        style: context.textTheme.titleLarge?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _AccountBadge extends StatelessWidget {
  const _AccountBadge({this.accountType});

  final String? accountType;

  @override
  Widget build(BuildContext context) {
    final label = (accountType == null || accountType!.isEmpty)
        ? 'Student'
        : accountType![0].toUpperCase() + accountType!.substring(1);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.verified_rounded, size: 13, color: Colors.white),
          const SizedBox(width: 4),
          Text(
            label,
            style: context.textTheme.labelSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
