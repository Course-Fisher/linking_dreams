import 'package:flutter/material.dart';

import '../../../../core/index.dart';
import '../../cubit/index.dart';

/// Phone numbers the backend accepts (`^\+?[0-9]{7,15}$`) once spaces,
/// dashes and brackets are stripped.
String? validatePhone(String? value, {required bool required}) {
  final raw = value?.trim() ?? '';
  if (raw.isEmpty) return required ? 'Phone number is required' : null;
  if (!RegExp(r'^\+?\d{7,15}$').hasMatch(normalizePhone(raw))) {
    return 'Enter a valid phone number';
  }
  return null;
}

/// Strips the separators people type so the number matches the backend's
/// `^\+?[0-9]{7,15}$`.
String normalizePhone(String value) =>
    value.trim().replaceAll(RegExp(r'[\s\-()]'), '');

/// `400 PROFILE_INCOMPLETE` from `POST /enrollments/intent`: the student has
/// no phone number on file yet.
bool isProfileIncomplete(Failure? failure) =>
    failure is ServerFailure && failure.code == 'PROFILE_INCOMPLETE';

/// The gate in front of a free trial or an enrollment: the server refuses
/// both (`400 PROFILE_INCOMPLETE`) until the student has a phone number.
///
/// Checks `GET /students/me` → `isProfileComplete` and, when it's false, asks
/// for the number in a popup and saves it (`PATCH /students/me`). Returns true
/// when the caller may go on — the profile was already complete, or the
/// number was just saved. If the check itself can't be made (offline), it
/// lets the caller through and the server has the last word.
///
/// [force] skips the check and asks straight away — the server has already
/// answered `PROFILE_INCOMPLETE`.
Future<bool> ensurePhoneNumber(
  BuildContext context, {
  bool force = false,
}) async {
  if (!locator.isRegistered<ProfileCubit>()) return true;
  final cubit = locator<ProfileCubit>();
  if (!force) {
    if (cubit.state.profile?.isComplete ?? false) return true;
    final fresh = await cubit.refreshProfile();
    if (fresh == null || fresh.isComplete) return true;
  }
  if (!context.mounted) return false;
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => _PhoneNumberDialog(
      cubit: cubit,
      initial: cubit.state.profile?.phoneNumber,
    ),
  );
  return saved ?? false;
}

class _PhoneNumberDialog extends StatefulWidget {
  const _PhoneNumberDialog({required this.cubit, this.initial});

  final ProfileCubit cubit;
  final String? initial;

  @override
  State<_PhoneNumberDialog> createState() => _PhoneNumberDialogState();
}

class _PhoneNumberDialogState extends State<_PhoneNumberDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _phone = TextEditingController(text: widget.initial);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final failure = await widget.cubit.updateProfile(
      phoneNumber: normalizePhone(_phone.text),
    );
    if (!mounted) return;
    if (failure == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _saving = false;
      _error = failure.displayMessage;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Complete your profile'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Add your phone number to continue. We use it to reach you '
              'about your classes and payments.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppConstants.spacingMd),
            TextFormField(
              controller: _phone,
              autofocus: true,
              enabled: !_saving,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              maxLength: 20,
              decoration: const InputDecoration(
                labelText: 'Phone number',
                hintText: '+9779800000000',
                prefixIcon: Icon(Icons.phone_outlined),
                counterText: '',
              ),
              validator: (v) => validatePhone(v, required: true),
              onFieldSubmitted: (_) => _save(),
            ),
            if (_error != null) ...[
              const SizedBox(height: AppConstants.spacingSm),
              Text(
                _error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save & continue'),
        ),
      ],
    );
  }
}
