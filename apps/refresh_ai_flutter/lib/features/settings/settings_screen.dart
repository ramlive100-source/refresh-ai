import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:refresh_ai_flutter/app/app_providers.dart';
import 'package:refresh_ai_flutter/core/config/app_config.dart';
import 'package:refresh_ai_flutter/core/widgets/backend_url_dialog.dart';
import 'package:refresh_ai_flutter/core/widgets/refresh_card.dart';
import 'package:refresh_ai_flutter/theme/app_colors.dart';
import 'package:refresh_ai_flutter/theme/app_spacing.dart';
import 'package:refresh_ai_flutter/theme/app_typography.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _photoCtrl = TextEditingController();
  String? _syncedProfileKey;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _photoCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveProfileFields() async {
    final ok = await ref.read(settingsControllerProvider.notifier).updateSettings(
          displayName: _nameCtrl.text.trim(),
          photoUrl: _photoCtrl.text.trim(),
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? 'Profile settings saved' : 'Failed to save settings')),
    );
  }

  Future<void> _exportData() async {
    final exported =
        await ref.read(authControllerProvider.notifier).exportAccountData();
    if (!mounted || exported == null) return;
    final formatted = const JsonEncoder.withIndent('  ').convert(exported);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Account Data Export'),
        content: SizedBox(
          width: 480,
          height: 320,
          child: SingleChildScrollView(
            child: SelectableText(
              formatted,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: formatted));
              ScaffoldMessenger.of(ctx).showSnackBar(
                const SnackBar(content: Text('JSON export copied to clipboard')),
              );
            },
            child: const Text('Copy JSON'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const _DeleteAccountDialog(),
    );
    if (confirmed == true) {
      await ref.read(authControllerProvider.notifier).deleteAccount();
    }
  }

  Future<void> _editServerUrl() async {
    await showDialog<void>(
      context: context,
      builder: (_) => BackendEndpointDialog(
        initialUrl: ref.read(backendEndpointProvider),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = RefreshAiPalette.of(context);
    final auth = ref.watch(authControllerProvider);
    final settings = ref.watch(settingsControllerProvider);
    final prefs = settings.preferences;
    final notifier = ref.read(settingsControllerProvider.notifier);

    final profileKey = '${auth.user?.id}|${auth.user?.displayName}|${auth.user?.photoUrl}';
    if (auth.user != null && _syncedProfileKey != profileKey) {
      _nameCtrl.text = auth.user!.displayName ?? '';
      _photoCtrl.text = auth.user!.photoUrl ?? '';
      _syncedProfileKey = profileKey;
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.s16),
          children: <Widget>[
            Text(
              'Settings',
              style: AppTypography.screenTitle.copyWith(color: palette.textPrimary),
            ),
            if (settings.errorMessage != null) ...<Widget>[
              const SizedBox(height: AppSpacing.s12),
              RefreshSurfaceCard(
                borderColor: palette.danger.withValues(alpha: 0.5),
                padding: const EdgeInsets.all(AppSpacing.s12),
                child: Text(
                  settings.errorMessage!,
                  style: AppTypography.label.copyWith(color: palette.danger),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.s16),
            RefreshSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Identity & Profile',
                    style: AppTypography.sectionHeading.copyWith(color: palette.textPrimary),
                  ),
                  const SizedBox(height: AppSpacing.s12),
                  TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(labelText: 'Display Name'),
                  ),
                  const SizedBox(height: AppSpacing.s12),
                  TextField(
                    controller: _photoCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Profile Photo URL (optional)',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      onPressed: settings.saving ? null : _saveProfileFields,
                      child: const Text('Save Profile'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.s16),
            RefreshSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Appearance',
                    style: AppTypography.sectionHeading.copyWith(color: palette.textPrimary),
                  ),
                  const SizedBox(height: AppSpacing.s8),
                  RadioGroup<RefreshAiThemeMode>(
                    groupValue: prefs.theme,
                    onChanged: (val) {
                      if (val != null) notifier.updateSettings(theme: val);
                    },
                    child: Column(
                      children: <Widget>[
                        for (final mode in RefreshAiThemeMode.values)
                          RadioListTile<RefreshAiThemeMode>(
                            value: mode,
                            contentPadding: EdgeInsets.zero,
                            title: Text(mode.title),
                            subtitle: Text(mode.subtitle),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.s16),
            RefreshSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Assistant Preferences',
                    style: AppTypography.sectionHeading.copyWith(color: palette.textPrimary),
                  ),
                  const SizedBox(height: AppSpacing.s12),
                  DropdownButtonFormField<String>(
                    initialValue: prefs.language,
                    decoration: const InputDecoration(labelText: 'Language Preference'),
                    items: const <DropdownMenuItem<String>>[
                      DropdownMenuItem(value: 'en', child: Text('English')),
                      DropdownMenuItem(value: 'hi', child: Text('Hindi')),
                      DropdownMenuItem(value: 'hinglish', child: Text('Hinglish')),
                    ],
                    onChanged: (val) {
                      if (val != null) notifier.updateSettings(language: val);
                    },
                  ),
                  const SizedBox(height: AppSpacing.s12),
                  DropdownButtonFormField<String>(
                    initialValue: prefs.responseStyle,
                    decoration: const InputDecoration(labelText: 'Response Style'),
                    items: const <DropdownMenuItem<String>>[
                      DropdownMenuItem(value: 'balanced', child: Text('Balanced')),
                      DropdownMenuItem(value: 'concise', child: Text('Concise')),
                      DropdownMenuItem(value: 'detailed', child: Text('Detailed')),
                      DropdownMenuItem(value: 'technical', child: Text('Technical')),
                    ],
                    onChanged: (val) {
                      if (val != null) notifier.updateSettings(responseStyle: val);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.s16),
            RefreshSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Memory & Privacy Controls',
                    style: AppTypography.sectionHeading.copyWith(color: palette.textPrimary),
                  ),
                  const SizedBox(height: AppSpacing.s8),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Enable Long-Term Memory'),
                    subtitle: const Text(
                      'Include your approved memories in assistant system context.',
                    ),
                    value: prefs.memoryEnabled,
                    onChanged: (val) => notifier.updateSettings(memoryEnabled: val),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Suggest Memory Candidates'),
                    subtitle: const Text(
                      'Detect potential preferences for your confirmation (never auto-saves secrets).',
                    ),
                    value: prefs.memoryAutoSuggest,
                    onChanged: prefs.memoryEnabled
                        ? (val) => notifier.updateSettings(memoryAutoSuggest: val)
                        : null,
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('REFRESH App Integration Consent'),
                    subtitle: Text(
                      settings.refreshIntegrationAvailable
                          ? 'Allow authorized REFRESH transformation metric lookup when confirmed.'
                          : 'Disabled until a live REFRESH personal transformation API is connected.',
                    ),
                    value: prefs.refreshIntegrationConsent,
                    onChanged: settings.refreshIntegrationAvailable
                        ? (val) => notifier.updateSettings(
                              refreshIntegrationConsent: val,
                            )
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.s8),
                  Text(
                    'Privacy Notice: Conversations and approved memories are stored per authenticated Firebase account in PostgreSQL. API keys stay strictly on the server.',
                    style: AppTypography.caption.copyWith(color: palette.textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.s16),
            RefreshSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Connection, Security & Account',
                    style: AppTypography.sectionHeading.copyWith(color: palette.textPrimary),
                  ),
                  const SizedBox(height: AppSpacing.s12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.dns_outlined),
                    title: const Text('Backend API Endpoint'),
                    subtitle: Text(ref.watch(backendEndpointProvider)),
                    trailing: AppConfig.allowCustomEndpointEditing
                        ? const Icon(Icons.edit_outlined, size: 18)
                        : const Icon(Icons.lock_outline, size: 18),
                    onTap: AppConfig.allowCustomEndpointEditing
                        ? _editServerUrl
                        : null,
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.download_outlined),
                    title: const Text('Export My Data (JSON)'),
                    subtitle: const Text(
                      'Download conversations, memories, preferences, and usage.',
                    ),
                    onTap: _exportData,
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.logout_rounded, color: palette.textPrimary),
                    title: const Text('Sign Out'),
                    onTap: () => ref.read(authControllerProvider.notifier).signOut(),
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.delete_forever_outlined, color: palette.danger),
                    title: Text(
                      'Delete Account & All Data',
                      style: TextStyle(color: palette.danger),
                    ),
                    onTap: _confirmDeleteAccount,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final TextEditingController _confirmCtrl = TextEditingController();

  @override
  void dispose() {
    _confirmCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Delete Account Permanently'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            'This permanently removes your account, conversations, messages, memories, usage history, and preferences. Type DELETE to confirm.',
          ),
          const SizedBox(height: AppSpacing.s12),
          TextField(
            controller: _confirmCtrl,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Type DELETE'),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _confirmCtrl.text.trim() == 'DELETE'
              ? () => Navigator.of(context).pop(true)
              : null,
          child: const Text('Delete Account'),
        ),
      ],
    );
  }
}
