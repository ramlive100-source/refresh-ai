import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:refresh_ai_flutter/app/app_providers.dart';
import 'package:refresh_ai_flutter/core/config/app_config.dart';
import 'package:refresh_ai_flutter/theme/app_colors.dart';
import 'package:refresh_ai_flutter/theme/app_spacing.dart';
import 'package:refresh_ai_flutter/theme/app_typography.dart';

class BackendEndpointDialog extends ConsumerStatefulWidget {
  const BackendEndpointDialog({
    super.key,
    required this.initialUrl,
    this.showLoopbackHint = false,
  });

  final String initialUrl;
  final bool showLoopbackHint;

  @override
  ConsumerState<BackendEndpointDialog> createState() =>
      _BackendEndpointDialogState();
}

class _BackendEndpointDialogState
    extends ConsumerState<BackendEndpointDialog> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.initialUrl);
  String? _errorText;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final err = await ref
        .read(backendEndpointProvider.notifier)
        .setBackendUrl(_ctrl.text);
    if (!mounted) return;
    if (err != null) {
      setState(() => _errorText = err);
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Backend Server URL'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TextField(
            controller: _ctrl,
            decoration: InputDecoration(
              labelText: 'FastAPI Base URL',
              hintText: 'https://api.refresh-ai.example',
              errorText: _errorText,
            ),
          ),
          if (widget.showLoopbackHint) ...<Widget>[
            const SizedBox(height: AppSpacing.s8),
            Text(
              'Physical phone Wi-Fi: http://192.168.1.2:8000\nAndroid emulator: http://10.0.2.2:8000\nLocal Web: http://127.0.0.1:8000',
              style: AppTypography.caption.copyWith(
                color: RefreshAiPalette.of(context).textSecondary,
              ),
            ),
          ],
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () {
            setState(() {
              _ctrl.text = AppConfig.defaultBackendBaseUrl;
              _errorText = null;
            });
          },
          child: const Text('Use Default'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}

