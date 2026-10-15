import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/index.dart';
import '../../cubit/index.dart';

/// "Pay via QR" bottom sheet for manual checkout: shows the platform QR code,
/// then collects the phone number paid from + a payment screenshot and
/// submits them as proof. Opened automatically once
/// [ManualCheckoutCubit.startCheckout] reaches [ManualCheckoutStatus.awaitingProof]
/// or [ManualCheckoutStatus.submitted] (a resumed order that's already under
/// review).
class ManualPaymentSheet extends StatefulWidget {
  const ManualPaymentSheet({super.key, required this.cubit});

  final ManualCheckoutCubit cubit;

  static Future<void> show(BuildContext context, ManualCheckoutCubit cubit) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => BlocProvider<ManualCheckoutCubit>.value(
        value: cubit,
        child: ManualPaymentSheet(cubit: cubit),
      ),
    );
  }

  @override
  State<ManualPaymentSheet> createState() => _ManualPaymentSheetState();
}

class _ManualPaymentSheetState extends State<ManualPaymentSheet> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _phoneController = TextEditingController();
  File? _proofFile;

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    final picked = await _picker.pickImage(
      source: source,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;
    setState(() => _proofFile = File(picked.path));
  }

  void _showImageSourcePicker() {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take photo'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _pickImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _pickImage(ImageSource.gallery);
              },
            ),
            const SizedBox(height: AppConstants.spacingSm),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    final file = _proofFile;
    final phone = _phoneController.text.trim();
    if (file == null) {
      context.showSnackBar('Add a payment screenshot', isError: true);
      return;
    }
    if (phone.isEmpty) {
      context.showSnackBar('Enter the phone number used to pay', isError: true);
      return;
    }
    // Drop the keyboard first: the "under review" view replaces the form in
    // the same sheet, and a keyboard left up from the phone field would sit
    // over its button.
    FocusScope.of(context).unfocus();
    await widget.cubit.submitProof(file: file, phoneNumber: phone);
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ManualCheckoutCubit, ManualCheckoutState>(
      bloc: widget.cubit,
      builder: (context, state) {
        // Covers both a fresh submission (`submitted`) and resuming an order
        // whose proof was already sent (`awaitingProof` with a proof URL
        // already on the transaction) — same "under review" view either way.
        final underReview =
            state.status == ManualCheckoutStatus.submitted ||
            (state.transaction?.isAwaitingReview ?? false);
        return underReview
            ? _SubmittedView(onClose: () => Navigator.of(context).pop())
            : _buildForm(context, state);
      },
    );
  }

  Widget _buildForm(BuildContext context, ManualCheckoutState state) {
    final colors = context.colors;
    // Clears the keyboard *and* the gesture bar — `viewInsets` alone left the
    // Submit button half under the home indicator.
    final bottomInset = context.sheetBottomInset;
    final qrUrl = state.qr?.paymentQrImageUrl;
    final submitting = state.status == ManualCheckoutStatus.submittingProof;

    // The QR image + form + button can exceed the sheet's height on shorter
    // screens or once the keyboard opens for the phone field — scroll instead
    // of overflowing, and cap the sheet so it never grows past the screen.
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppConstants.spacingLg,
          AppConstants.spacingMd,
          AppConstants.spacingLg,
          AppConstants.spacingLg + bottomInset,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Pay via QR',
                    style: context.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            Text(
              'Scan the code below to pay, then upload your payment proof. '
              'An admin will review it shortly.',
              style: context.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppConstants.spacingMd),
            AspectRatio(
              aspectRatio: 1,
              child: qrUrl == null
                  ? Container(
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(
                          AppConstants.radius + 4,
                        ),
                      ),
                      child: const Center(child: CircularProgressIndicator()),
                    )
                  : AdaptiveImage(
                      imageUrl: qrUrl,
                      fit: BoxFit.contain,
                      backgroundColor: Colors.white,
                      border: Border.all(color: colors.outlineVariant),
                      borderRadius: BorderRadius.circular(
                        AppConstants.radius + 4,
                      ),
                    ),
            ),
            const SizedBox(height: AppConstants.spacingLg),
            Text(
              'Phone number used to pay',
              style: context.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppConstants.spacingXs),
            CustomTextField(
              controller: _phoneController,
              hintText: '98XXXXXXXX',
              keyboardType: TextInputType.phone,
              enabled: !submitting,
            ),
            const SizedBox(height: AppConstants.spacingMd),
            Text(
              'Payment screenshot',
              style: context.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppConstants.spacingXs),
            _ProofPicker(
              file: _proofFile,
              enabled: !submitting,
              onPick: _showImageSourcePicker,
              onClear: () => setState(() => _proofFile = null),
            ),
            const SizedBox(height: AppConstants.spacingLg),
            CustomButton(
              text: 'Submit proof',
              isLoading: submitting,
              onPressed: submitting ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _ProofPicker extends StatelessWidget {
  const _ProofPicker({
    required this.file,
    required this.enabled,
    required this.onPick,
    required this.onClear,
  });

  final File? file;
  final bool enabled;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final picked = file;
    if (picked == null) {
      return InkWell(
        onTap: enabled ? onPick : null,
        borderRadius: BorderRadius.circular(AppConstants.radius),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: AppConstants.spacingLg),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppConstants.radius),
            border: Border.all(color: colors.outlineVariant),
            color: colors.surfaceContainerLow,
          ),
          child: Column(
            children: [
              Icon(Icons.add_a_photo_outlined, color: colors.onSurfaceVariant),
              const SizedBox(height: AppConstants.spacingXs),
              Text(
                'Camera or gallery · Image, max 10MB',
                style: context.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Stack(
      children: [
        AdaptiveImage(
          imageUrl: picked.path,
          sourceType: ImageSourceType.file,
          height: 160,
          width: double.infinity,
          fit: BoxFit.cover,
          borderRadius: BorderRadius.circular(AppConstants.radius),
        ),
        Positioned(
          top: AppConstants.spacingXs,
          right: AppConstants.spacingXs,
          child: _RemoveButton(onTap: enabled ? onClear : null),
        ),
        if (enabled)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Material(
              color: Colors.black.withValues(alpha: 0.55),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(AppConstants.radius),
              ),
              child: InkWell(
                onTap: onPick,
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(AppConstants.radius),
                ),
                child: const Padding(
                  padding: EdgeInsets.symmetric(
                    vertical: AppConstants.spacingXs,
                  ),
                  child: Text(
                    'Change photo',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _RemoveButton extends StatelessWidget {
  const _RemoveButton({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.55),
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: const Padding(
          padding: EdgeInsets.all(4),
          child: Icon(Icons.close_rounded, size: 16, color: Colors.white),
        ),
      ),
    );
  }
}

class _SubmittedView extends StatelessWidget {
  const _SubmittedView({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // Same rules as the form: clear the keyboard and the gesture bar, and
    // scroll rather than push "Got it" off a short screen.
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppConstants.spacingLg,
          AppConstants.spacingLg,
          AppConstants.spacingLg,
          AppConstants.spacingLg + context.sheetBottomInset,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.hourglass_top_rounded, size: 40, color: colors.primary),
            const SizedBox(height: AppConstants.spacingMd),
            Text(
              'Payment under review',
              style: context.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: AppConstants.spacingSm),
            Text(
              "We've received your payment proof. An admin will review it "
              'shortly — check back on this course to see when it unlocks.',
              textAlign: TextAlign.center,
              style: context.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppConstants.spacingLg),
            CustomButton(text: 'Got it', onPressed: onClose),
          ],
        ),
      ),
    );
  }
}
