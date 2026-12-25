import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../auth/auth_state.dart';

class ProfileScreen extends StatelessWidget {
  final AuthState authState;

  const ProfileScreen({super.key, required this.authState});

  @override
  Widget build(BuildContext context) {
    final user = authState.user;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
      ),
      body: SingleChildScrollView(
        padding: AppSpacing.paddingLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Profile Header
            Center(
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 40,
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                    child: Text(
                      user?.username.isNotEmpty == true
                          ? user!.username.substring(0, 1).toUpperCase()
                          : '?',
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            color: Theme.of(context).colorScheme.onPrimary,
                          ),
                    ),
                  ),
                  AppSpacing.gapMd,
                  Text(
                    (user?.username == null || user!.username.isEmpty)
                        ? 'Unknown User'
                        : user.username,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  AppSpacing.gapXs,
                  Text(
                    (user?.email == null || user!.email.isEmpty)
                        ? 'No email provided'
                        : user.email,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                        ),
                  ),
                ],
              ),
            ),
            AppSpacing.gapXl,

            // Account Section
            Text(
              'Account',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            AppSpacing.gapSm,
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.person_outline),
                    title: const Text('Username'),
                    subtitle: Text((user?.username == null || user!.username.isEmpty)
                        ? 'Not set'
                        : user.username),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.email_outlined),
                    title: const Text('Email'),
                    subtitle: Text((user?.email == null || user!.email.isEmpty)
                        ? 'Not set'
                        : user.email),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.badge_outlined),
                    title: const Text('User ID'),
                    subtitle: Text(user?.id.toString() ?? 'Not set'),
                  ),
                ],
              ),
            ),
            AppSpacing.gapLg,

            // Settings Section
            Text(
              'Settings',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            AppSpacing.gapSm,
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.settings_outlined),
                    title: const Text('Settings'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      context.go('/profile/settings');
                    },
                  ),
                ],
              ),
            ),
            AppSpacing.gapXl,

            // Logout Section
            AppButton(
              text: 'Logout',
              onPressed: () {
                authState.logout();
              },
            ),
            AppSpacing.gapMd,
            SizedBox(
              width: double.infinity,
              height: 48.0,
              child: OutlinedButton.icon(
                onPressed: authState.isDeletingAccount
                    ? null
                    : () => _showDeleteAccountDialog(context),
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text(
                  'Delete Account',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.error.withValues(alpha: 0.6),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12.0),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showDeleteAccountDialog(BuildContext context) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DeleteAccountDialog(authState: authState),
    );
  }
}

class _DeleteAccountDialog extends StatefulWidget {
  final AuthState authState;

  const _DeleteAccountDialog({required this.authState});

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final TextEditingController _passwordController = TextEditingController();
  String? _dialogError;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final password = _passwordController.text;
    if (password.isEmpty) {
      setState(() {
        _dialogError = 'Please enter your password';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _dialogError = null;
    });

    final error = await widget.authState.deleteAccount(password);
    if (!mounted) return;

    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _isSubmitting = false;
        _dialogError = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_isSubmitting,
      child: AlertDialog(
        title: const Text('Delete Account'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Deleting your account permanently removes all your transactions, budgets, custom categories, custom payment methods, and custom exchange rates. This action cannot be undone.',
              ),
              AppSpacing.gapMd,
              TextField(
                controller: _passwordController,
                obscureText: true,
                enabled: !_isSubmitting,
                decoration: InputDecoration(
                  labelText: 'Confirm Password',
                  hintText: 'Enter your current password',
                  errorText: _dialogError,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onChanged: (_) {
                  if (_dialogError != null) {
                    setState(() {
                      _dialogError = null;
                    });
                  }
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: theme.colorScheme.error,
              foregroundColor: theme.colorScheme.onError,
            ),
            onPressed: _isSubmitting ? null : _submit,
            child: _isSubmitting
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: theme.colorScheme.onError,
                    ),
                  )
                : const Text('Delete Permanently'),
          ),
        ],
      ),
    );
  }
}
