import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:course_fisher/core/index.dart';
import 'package:course_fisher/feature/auth/cubit/index.dart';

/// Profile → Change password. For a signed-in user who knows their current
/// password; the forgot-password OTP flow covers everyone else.
///
/// The change revokes every other session, so on success this device either
/// carries on with a rotated token or — if the server revoked it too without
/// issuing a replacement — is signed out and sent to the login screen.
class ChangePasswordScreen extends StatelessWidget {
  const ChangePasswordScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider<ChangePasswordCubit>(
      create: (_) => locator<ChangePasswordCubit>(),
      child: const _ChangePasswordView(),
    );
  }
}

class _ChangePasswordView extends StatefulWidget {
  const _ChangePasswordView();

  @override
  State<_ChangePasswordView> createState() => _ChangePasswordViewState();
}

class _ChangePasswordViewState extends State<_ChangePasswordView> {
  final _formKey = GlobalKey<FormState>();
  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();

  /// Messages the *server* rejected a field with (a wrong current password is
  /// only knowable after the round trip). Cleared as soon as that field is
  /// edited, so a stale error can't outlive the value it was about.
  final _serverErrors = <ChangePasswordField, String>{};

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _clearServerError(ChangePasswordField field) {
    if (_serverErrors.remove(field) != null) setState(() {});
  }

  void _submit() {
    context.unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    context.read<ChangePasswordCubit>().submit(
      currentPassword: _currentController.text,
      newPassword: _newController.text,
    );
  }

  void _onFailure(Failure failure) {
    final rejection = describeChangePasswordFailure(failure);
    if (rejection.field != null) {
      setState(() => _serverErrors[rejection.field!] = rejection.message);
      // Re-run validation so the message appears under the field it belongs to.
      _formKey.currentState?.validate();
    }
    context.showSnackBar(rejection.message, isError: true);
  }

  void _onSuccess(bool sessionEnded) {
    if (!sessionEnded) {
      context.showSnackBarThen(
        'Password changed. Other devices have been signed out.',
        action: () {
          if (context.canPop()) context.pop();
        },
      );
      return;
    }
    // The server revoked this session too and gave us nothing to replace it
    // with. Tear it down here rather than let the next request 401 — the
    // router's auth guard then routes to login.
    context.showSnackBarThen(
      'Password changed. Please log in again with your new password.',
      action: () => locator<AuthCubit>().onSessionExpired(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<ChangePasswordCubit, ChangePasswordState>(
      listenWhen: (previous, current) => previous.status != current.status,
      listener: (context, state) {
        if (state.status.isSuccess) {
          _onSuccess(state.sessionEnded);
        } else if (state.status.isFailure && state.failure != null) {
          _onFailure(state.failure!);
        }
      },
      child: BaseScaffoldWrapper(
        appBar: AppBar(title: const Text('Change password')),
        isScreenScrollable: true,
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.symmetric(
              vertical: AppConstants.spacingMd,
            ),
            children: [
              Text(
                'Enter your current password, then choose a new one. '
                'Changing it signs you out everywhere else.',
                style: context.textTheme.bodyMedium?.copyWith(
                  color: context.colors.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: AppConstants.spacingLg),
              CustomTextField(
                controller: _currentController,
                labelText: 'Current password',
                isPassword: true,
                textInputAction: TextInputAction.next,
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                onChanged: (_) =>
                    _clearServerError(ChangePasswordField.currentPassword),
                validator: (value) {
                  if ((value ?? '').isEmpty) {
                    return 'Enter your current password';
                  }
                  return _serverErrors[ChangePasswordField.currentPassword];
                },
              ),
              const SizedBox(height: AppConstants.spacingMd),
              CustomTextField(
                controller: _newController,
                labelText: 'New password',
                hintText: 'At least 8 characters',
                isPassword: true,
                textInputAction: TextInputAction.next,
                prefixIcon: const Icon(Icons.lock_reset_rounded),
                onChanged: (_) =>
                    _clearServerError(ChangePasswordField.newPassword),
                validator: (value) {
                  final password = value ?? '';
                  if (password.isEmpty) return 'Create a new password';
                  if (password.length < 8) {
                    return 'Password must be at least 8 characters';
                  }
                  if (password == _currentController.text) {
                    return 'Choose a password you haven\'t used here before';
                  }
                  return _serverErrors[ChangePasswordField.newPassword];
                },
              ),
              const SizedBox(height: AppConstants.spacingMd),
              CustomTextField(
                controller: _confirmController,
                labelText: 'Confirm new password',
                hintText: 'Re-enter your new password',
                isPassword: true,
                textInputAction: TextInputAction.done,
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                validator: (value) => (value ?? '') != _newController.text
                    ? 'Passwords do not match'
                    : null,
                onFieldSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: AppConstants.spacingLg),
              BlocBuilder<ChangePasswordCubit, ChangePasswordState>(
                buildWhen: (p, c) => p.status != c.status,
                builder: (context, state) {
                  // Stays disabled after a success: the screen is on its way out
                  // (pop, or a trip to login) and the old password no longer
                  // exists to submit again.
                  final busy =
                      state.status.isSubmitting || state.status.isSuccess;
                  return FilledButton(
                    onPressed: busy ? null : _submit,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppConstants.spacingMd,
                      ),
                    ),
                    child: state.status.isSubmitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Update password'),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
