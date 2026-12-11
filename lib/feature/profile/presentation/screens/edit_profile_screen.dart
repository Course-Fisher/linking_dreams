import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import 'package:go_router/go_router.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../../home/models/index.dart';
import '../../../home/services/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';
import '../widgets/phone_number_prompt.dart';

/// Edits the student's profile via `PATCH /students/me` — the starred fields
/// (name, phone, date of birth, academic background, current and home
/// address) plus WhatsApp, occupation and bio — and the photo via
/// `POST /students/me/avatar`. The academic background and occupation
/// dropdowns come from `GET /students/me/options`. Interests are shown
/// read-only with a link to the interests screen.
///
/// The backend saves a partial profile; the stars are enforced here so the
/// student fills them in.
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
  late final TextEditingController _currentAddress;
  late final TextEditingController _homeAddress;
  late final TextEditingController _bio;
  DateTime? _dateOfBirth;
  String? _academic;
  String? _occupation;

  /// Free-text academic background an older app version saved, which isn't
  /// one of the listed values. Shown as a hint so the student can re-pick.
  String? _legacyAcademic;

  bool _saving = false;
  bool _uploadingPhoto = false;
  bool _optionsFailed = false;

  @override
  void initState() {
    super.initState();
    final cubit = context.read<ProfileCubit>();
    final profile = cubit.state.profile;
    _name = TextEditingController(text: profile?.name ?? '');
    _phone = TextEditingController(text: profile?.phoneNumber ?? '');
    _whatsapp = TextEditingController(text: profile?.whatsappNumber ?? '');
    _currentAddress = TextEditingController(
      text: profile?.currentAddress ?? '',
    );
    _homeAddress = TextEditingController(text: profile?.homeAddress ?? '');
    _bio = TextEditingController(text: profile?.bio ?? '');
    _dateOfBirth = profile?.dateOfBirth;
    _academic = _blankToNull(profile?.academic);
    _occupation = _blankToNull(profile?.occupation);
    final cached = cubit.state.options;
    if (cached != null) {
      _reconcileWithOptions(cached);
    } else {
      _loadOptions();
    }
  }

  Future<void> _loadOptions() async {
    if (_optionsFailed) setState(() => _optionsFailed = false);
    final options = await context.read<ProfileCubit>().loadOptions();
    if (!mounted) return;
    setState(() {
      if (options == null) {
        _optionsFailed = true;
      } else {
        _reconcileWithOptions(options);
      }
    });
  }

  static String? _blankToNull(String? v) =>
      (v == null || v.trim().isEmpty) ? null : v;

  /// A saved value the dropdown doesn't list can't be its selection (the
  /// dropdown asserts on it). Academic free text is kept as a hint; an
  /// unknown occupation is dropped since the server only accepts listed ones.
  void _reconcileWithOptions(ProfileOptions options) {
    if (_academic != null &&
        ProfileOptions.labelFor(options.academicBackgrounds, _academic) ==
            null) {
      _legacyAcademic = _academic;
      _academic = null;
    }
    if (_occupation != null &&
        ProfileOptions.labelFor(options.occupations, _occupation) == null) {
      _occupation = null;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _whatsapp.dispose();
    _currentAddress.dispose();
    _homeAddress.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _pickDateOfBirth(FormFieldState<DateTime> field) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateOfBirth ?? DateTime(now.year - 18, now.month, now.day),
      firstDate: DateTime(now.year - 100),
      lastDate: now,
      helpText: 'Date of birth',
    );
    if (picked != null && mounted) {
      setState(() => _dateOfBirth = picked);
      field.didChange(picked);
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final failure = await context.read<ProfileCubit>().updateProfile(
      name: _name.text.trim(),
      phoneNumber: normalizePhone(_phone.text),
      // Optional: an empty WhatsApp clears it rather than being left out.
      whatsappNumber: _whatsapp.text.trim().isEmpty
          ? ''
          : normalizePhone(_whatsapp.text),
      academic: _academic,
      occupation: _occupation,
      dateOfBirth: _dateOfBirth,
      currentAddress: _currentAddress.text.trim(),
      homeAddress: _homeAddress.text.trim(),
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

  static String? _required(String? v, String label) =>
      (v?.trim().isEmpty ?? true) ? '$label is required' : null;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ProfileCubit>().state;
    final profile = state.profile;
    final options = state.options;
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
              validator: (v) => _required(v, 'Name'),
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
              validator: (v) => validatePhone(v, required: true),
            ),
            const SizedBox(height: AppConstants.spacingMd),
            _FieldLabel('WhatsApp number'),
            TextFormField(
              controller: _whatsapp,
              keyboardType: TextInputType.phone,
              maxLength: 20,
              decoration: const InputDecoration(
                hintText: 'If different from your phone',
                prefixIcon: Icon(Icons.chat_outlined),
                counterText: '',
              ),
              validator: (v) => validatePhone(v, required: false),
            ),
            const SizedBox(height: AppConstants.spacingMd),
            _FieldLabel('Date of birth', required: true),
            FormField<DateTime>(
              initialValue: _dateOfBirth,
              validator: (_) =>
                  _dateOfBirth == null ? 'Date of birth is required' : null,
              builder: (field) => InkWell(
                borderRadius: BorderRadius.circular(AppConstants.radius),
                onTap: () => _pickDateOfBirth(field),
                child: InputDecorator(
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.cake_outlined),
                    suffixIcon: const Icon(
                      Icons.calendar_today_outlined,
                      size: 18,
                    ),
                    errorText: field.errorText,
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
            ),
            const SizedBox(height: AppConstants.spacingMd),
            _FieldLabel('Academic background', required: true),
            _OptionDropdown(
              key: ValueKey('academic-${options != null}'),
              options: options?.academicBackgrounds,
              value: _academic,
              hint: 'Select your academic background',
              icon: Icons.school_outlined,
              helperText: _legacyAcademic == null
                  ? null
                  : 'Previously entered: $_legacyAcademic',
              loadFailed: _optionsFailed,
              onRetry: _loadOptions,
              onChanged: (v) => setState(() => _academic = v),
              validator: (v) =>
                  v == null ? 'Academic background is required' : null,
            ),
            const SizedBox(height: AppConstants.spacingMd),
            _FieldLabel('Occupation'),
            _OptionDropdown(
              key: ValueKey('occupation-${options != null}'),
              options: options?.occupations,
              value: _occupation,
              hint: 'Select your occupation',
              icon: Icons.work_outline_rounded,
              loadFailed: _optionsFailed,
              onRetry: _loadOptions,
              onChanged: (v) => setState(() => _occupation = v),
            ),
            const SizedBox(height: AppConstants.spacingMd),
            _FieldLabel('Current address', required: true),
            TextFormField(
              controller: _currentAddress,
              textCapitalization: TextCapitalization.words,
              maxLength: 500,
              maxLines: 2,
              minLines: 1,
              decoration: const InputDecoration(
                hintText: 'Where you live now',
                prefixIcon: Icon(Icons.location_on_outlined),
                counterText: '',
              ),
              validator: (v) => _required(v, 'Current address'),
            ),
            const SizedBox(height: AppConstants.spacingMd),
            _FieldLabel('Home address', required: true),
            TextFormField(
              controller: _homeAddress,
              textCapitalization: TextCapitalization.words,
              maxLength: 500,
              maxLines: 2,
              minLines: 1,
              decoration: const InputDecoration(
                hintText: 'Your permanent address',
                prefixIcon: Icon(Icons.home_outlined),
                counterText: '',
              ),
              validator: (v) => _required(v, 'Home address'),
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
            const SizedBox(height: AppConstants.spacingMd),
            _InterestsField(categoryIds: state.preferences),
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

/// A dropdown over a list from `GET /students/me/options`. While the list is
/// loading it shows a disabled field; if it never arrives, a retry link.
class _OptionDropdown extends StatelessWidget {
  const _OptionDropdown({
    super.key,
    required this.options,
    required this.value,
    required this.hint,
    required this.icon,
    required this.onChanged,
    required this.onRetry,
    required this.loadFailed,
    this.validator,
    this.helperText,
  });

  final List<ProfileOption>? options;
  final String? value;
  final String hint;
  final IconData icon;
  final ValueChanged<String?> onChanged;
  final VoidCallback onRetry;
  final bool loadFailed;
  final FormFieldValidator<String>? validator;
  final String? helperText;

  @override
  Widget build(BuildContext context) {
    final items = options;
    // The dropdown asserts if its value isn't one of its items.
    final listed = items != null && items.any((o) => o.value == value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          initialValue: listed ? value : null,
          isExpanded: true,
          decoration: InputDecoration(
            prefixIcon: Icon(icon),
            helperText: helperText,
          ),
          hint: Text(
            items != null
                ? hint
                : loadFailed
                ? 'Couldn\'t load the list'
                : 'Loading…',
          ),
          items: [
            for (final option in items ?? const <ProfileOption>[])
              DropdownMenuItem(
                value: option.value,
                child: Text(option.label, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: items == null ? null : onChanged,
          validator: validator,
        ),
        if (items == null && loadFailed)
          TextButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    );
  }
}

/// The student's interests, read-only, with a link to the interests screen
/// (`GET /students/me/preferences` ids, titled from `GET /categories`).
class _InterestsField extends StatefulWidget {
  const _InterestsField({required this.categoryIds});

  final List<int> categoryIds;

  @override
  State<_InterestsField> createState() => _InterestsFieldState();
}

class _InterestsFieldState extends State<_InterestsField> {
  late final Future<List<CategoryModel>> _categories = locator<HomeService>()
      .fetchCategories()
      .then((r) => r.dataOrNull ?? const <CategoryModel>[]);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Interests',
                style: context.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton(
              onPressed: () => context.pushNamed(AppRoutes.preferences),
              child: const Text('Edit'),
            ),
          ],
        ),
        FutureBuilder<List<CategoryModel>>(
          future: _categories,
          builder: (context, snapshot) {
            final byId = {for (final c in snapshot.data ?? const []) c.id: c};
            final titles = [
              for (final id in widget.categoryIds)
                if (byId[id] != null) byId[id]!.title,
            ];
            final text = widget.categoryIds.isEmpty
                ? 'No interests chosen yet'
                : titles.isEmpty
                ? (snapshot.connectionState == ConnectionState.done
                      ? '${widget.categoryIds.length} selected'
                      : '…')
                : titles.join(', ');
            return _ReadOnlyBox(text: text, colors: colors);
          },
        ),
      ],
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

class _ReadOnlyBox extends StatelessWidget {
  const _ReadOnlyBox({required this.text, required this.colors});

  final String text;
  final ColorScheme colors;

  @override
  Widget build(BuildContext context) {
    return Container(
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
        text,
        style: context.textTheme.bodyMedium?.copyWith(
          color: colors.onSurfaceVariant,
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
