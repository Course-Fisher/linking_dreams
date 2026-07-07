import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../cubit/index.dart';

/// Edits the mutable profile fields (`phoneNumber`, `bio`) via
/// `PATCH /students/me`. Uses the shared [ProfileCubit] so the Profile tab
/// reflects the change immediately.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final TextEditingController _phone;
  late final TextEditingController _bio;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final profile = context.read<ProfileCubit>().state.profile;
    _phone = TextEditingController(text: profile?.phoneNumber ?? '');
    _bio = TextEditingController(text: profile?.bio ?? '');
  }

  @override
  void dispose() {
    _phone.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    final failure = await context.read<ProfileCubit>().updateProfile(
      phoneNumber: _phone.text.trim(),
      bio: _bio.text.trim(),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (failure == null) {
      context.showSnackBar('Profile updated');
      Navigator.of(context).pop();
    } else {
      context.showFailureSnackBar(failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.read<ProfileCubit>().state.profile;
    return BaseScaffoldWrapper(
      appBar: AppBar(title: const Text('Edit profile')),
      isScreenScrollable: true,
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: AppConstants.spacingMd),
        children: [
          if (profile != null) ...[
            _ReadOnlyField(label: 'Name', value: profile.name),
            const SizedBox(height: AppConstants.spacingMd),
            _ReadOnlyField(label: 'Email', value: profile.email),
            const SizedBox(height: AppConstants.spacingLg),
          ],
          Text(
            'Phone number',
            style: context.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppConstants.spacingSm),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            maxLength: 32,
            decoration: const InputDecoration(
              hintText: '+9779800000000',
              prefixIcon: Icon(Icons.phone_outlined),
            ),
          ),
          const SizedBox(height: AppConstants.spacingMd),
          Text(
            'Bio',
            style: context.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppConstants.spacingSm),
          TextField(
            controller: _bio,
            maxLines: 4,
            maxLength: 1000,
            decoration: const InputDecoration(
              hintText: 'Tell us a little about yourself',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: AppConstants.spacingLg),
          FilledButton(
            onPressed: _saving ? null : _save,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(
                vertical: AppConstants.spacingMd,
              ),
            ),
            child: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Save changes'),
          ),
        ],
      ),
    );
  }
}

class _ReadOnlyField extends StatelessWidget {
  const _ReadOnlyField({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: context.textTheme.labelSmall?.copyWith(
            color: colors.onSurfaceVariant,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: AppConstants.spacingMd,
            vertical: 14,
          ),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(AppConstants.radius),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Text(
            value.isEmpty ? '—' : value,
            style: context.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}
