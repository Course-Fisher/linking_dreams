import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';

/// Edits the student's profile via `PATCH /students/me` — name, phone
/// (required), WhatsApp (optional), academic background, date of birth,
/// address and bio — plus the photo via `POST /students/me/avatar`. Uses the
/// shared [ProfileCubit] so the Profile tab reflects the change immediately.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _whatsapp;
  late final TextEditingController _academic;
  late final TextEditingController _address;
  late final TextEditingController _bio;
  DateTime? _dateOfBirth;
  bool _saving = false;
  bool _uploadingPhoto = false;

  @override
  void initState() {
    super.initState();
    final profile = context.read<ProfileCubit>().state.profile;
    _name = TextEditingController(text: profile?.name ?? '');
    _phone = TextEditingController(text: profile?.phoneNumber ?? '');
    _whatsapp = TextEditingController(text: profile?.whatsappNumber ?? '');
    _academic = TextEditingController(text: profile?.academic ?? '');
    _address = TextEditingController(text: profile?.address ?? '');
    _bio = TextEditingController(text: profile?.bio ?? '');
    _dateOfBirth = profile?.dateOfBirth;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _whatsapp.dispose();
    _academic.dispose();
    _address.dispose();
    _bio.dispose();
    super.dispose();
  }

  /// Phone numbers the backend accepts: digits with an optional leading `+`,
  /// 7–15 of them once spaces/dashes are stripped.
  static String? _validatePhone(String? value, {required bool required}) {
    final raw = value?.trim() ?? '';
    if (raw.isEmpty) return required ? 'Phone number is required' : null;
    final digits = raw.replaceAll(RegExp(r'[\s\-()]'), '');
    if (!RegExp(r'^\+?\d{7,15}$').hasMatch(digits)) {
      return 'Enter a valid phone number';
    }
    return null;
  }

  Future<void> _pickDateOfBirth() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateOfBirth ?? DateTime(now.year - 18, now.month, now.day),
      firstDate: DateTime(now.year - 100),
      lastDate: now,
      helpText: 'Date of birth',
    );
    if (picked != null && mounted) setState(() => _dateOfBirth = picked);
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final failure = await context.read<ProfileCubit>().updateProfile(
      name: _name.text.trim(),
      phoneNumber: _phone.text.trim(),
      // Optional: an empty WhatsApp clears it rather than being left out.
      whatsappNumber: _whatsapp.text.trim(),
      academic: _academic.text.trim(),
      dateOfBirth: _dateOfBirth,
      address: _address.text.trim(),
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

  Future<void> _changePhoto() async {
    final file = await pickProfilePhoto(context);
    if (file == null || !mounted) return;
    setState(() => _uploadingPhoto = true);
    final failure = await context.read<ProfileCubit>().uploadAvatar(file);
    if (!mounted) return;
    setState(() => _uploadingPhoto = false);
    if (failure == null) {
      context.showSnackBar('Photo updated');
    } else {
      context.showFailureSnackBar(failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileCubit>().state.profile;
    final colors = context.colors;
    return BaseScaffoldWrapper(
      appBar: AppBar(title: const Text('Edit profile')),
      isScreenScrollable: true,
      body: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: AppConstants.spacingMd),
          children: [
            if (profile != null) ...[
              Center(
                child: _PhotoPicker(
                  student: profile,
                  busy: _uploadingPhoto,
                  onTap: _uploadingPhoto ? null : _changePhoto,
                ),
              ),
              const SizedBox(height: AppConstants.spacingLg),
              _ReadOnlyField(label: 'Email', value: profile.email),
              const SizedBox(height: AppConstants.spacingLg),
            ],
            _FieldLabel('Full name', required: true),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              maxLength: 80,
              decoration: const InputDecoration(
                hintText: 'Your name',
                prefixIcon: Icon(Icons.person_outline_rounded),
                counterText: '',
              ),
              validator: (v) =>
                  (v?.trim().isEmpty ?? true) ? 'Name is required' : null,
            ),
            const SizedBox(height: AppConstants.spacingMd),
            _FieldLabel('Phone number', required: true),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              maxLength: 20,
              decoration: const InputDecoration(
                hintText: '+9779800000000',
                prefixIcon: Icon(Icons.phone_outlined),
                counterText: '',
              ),
              validator: (v) => _validatePhone(v, required: true),
            ),
            const SizedBox(height: AppConstants.spacingMd),
            _FieldLabel('WhatsApp number'),
            TextFormField(
              controller: _whatsapp,
              keyboardType: TextInputType.phone,
              maxLength: 20,
              decoration: const InputDecoration(
                hintText: 'Optional — if different from your phone',
                prefixIcon: Icon(Icons.chat_outlined),
                counterText: '',
              ),
              validator: (v) => _validatePhone(v, required: false),
            ),
            const SizedBox(height: AppConstants.spacingMd),
            _FieldLabel('Date of birth'),
            InkWell(
              borderRadius: BorderRadius.circular(AppConstants.radius),
              onTap: _pickDateOfBirth,
              child: InputDecorator(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.cake_outlined),
                  suffixIcon: Icon(Icons.calendar_today_outlined, size: 18),
                ),
                child: Text(
                  _dateOfBirth == null
                      ? 'Select your date of birth'
                      : DateFormat.yMMMMd().format(_dateOfBirth!),
                  style: context.textTheme.bodyLarge?.copyWith(
                    color: _dateOfBirth == null
                        ? colors.onSurfaceVariant
                        : colors.onSurface,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppConstants.spacingMd),
            _FieldLabel('Academic background'),
            TextFormField(
              controller: _academic,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 120,
              decoration: const InputDecoration(
                hintText: 'e.g. +2 Science, BBA 2nd year',
                prefixIcon: Icon(Icons.school_outlined),
                counterText: '',
              ),
            ),
            const SizedBox(height: AppConstants.spacingMd),
            _FieldLabel('Address'),
            TextFormField(
              controller: _address,
              textCapitalization: TextCapitalization.words,
              maxLength: 200,
              maxLines: 2,
              decoration: const InputDecoration(
                hintText: 'City, district',
                prefixIcon: Icon(Icons.home_outlined),
                counterText: '',
              ),
            ),
            const SizedBox(height: AppConstants.spacingMd),
            _FieldLabel('Bio'),
            TextFormField(
              controller: _bio,
              maxLines: 4,
              maxLength: 1000,
              decoration: const InputDecoration(
                hintText: 'Tell us a little about yourself',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: AppConstants.spacingLg),
            CustomButton(
              text: 'Save changes',
              isLoading: _saving,
              onPressed: _saving ? null : _save,
            ),
            const SizedBox(height: AppConstants.spacingLg),
          ],
        ),
      ),
    );
  }
}

/// Lets the student pick a photo from the gallery or camera. Returns the
/// file, or null when they backed out. Shared with the Profile tab's avatar.
Future<File?> pickProfilePhoto(BuildContext context) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Choose from gallery'),
            onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
          ),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Take a photo'),
            onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
          ),
          const SizedBox(height: AppConstants.spacingSm),
        ],
      ),
    ),
  );
  if (source == null) return null;
  final picked = await ImagePicker().pickImage(
    source: source,
    maxWidth: 1200,
    maxHeight: 1200,
    imageQuality: 85,
  );
  return picked == null ? null : File(picked.path);
}

/// The avatar with a camera badge — tap to change.
class _PhotoPicker extends StatelessWidget {
  const _PhotoPicker({
    required this.student,
    required this.busy,
    required this.onTap,
  });

  final StudentModel student;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AdaptiveImage(
            imageUrl: student.avatarUrl,
            width: 96,
            height: 96,
            shape: BoxShape.circle,
            backgroundColor: colors.primary.withValues(alpha: 0.12),
            placeholderBuilder: (_) => _initials(context),
            errorBuilder: (_, _) => _initials(context),
          ),
          if (busy)
            const Positioned.fill(
              child: Center(
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
              ),
            ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: colors.primary,
                shape: BoxShape.circle,
                border: Border.all(color: colors.surface, width: 2),
              ),
              child: Icon(
                Icons.photo_camera_rounded,
                size: 16,
                color: colors.onPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _initials(BuildContext context) => Center(
    child: Text(
      student.initials,
      style: context.textTheme.headlineSmall?.copyWith(
        color: context.colors.primary,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label, {this.required = false});

  final String label;
  final bool required;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppConstants.spacingSm),
      child: Text.rich(
        TextSpan(
          text: label,
          style: context.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          children: [
            if (required)
              TextSpan(
                text: ' *',
                style: TextStyle(color: context.colors.error),
              )
            else
              TextSpan(
                text: '  (optional)',
                style: context.textTheme.labelSmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
          ],
        ),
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
