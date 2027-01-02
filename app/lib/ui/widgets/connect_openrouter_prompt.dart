import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../state/app_state.dart';
import '../help/more_help.dart';
import '../status_item_dialog.dart';
import 'common.dart';
import 'provider_keys.dart';

/// Offers **Connect OpenRouter** where open-weight models are found, while no
/// OpenRouter key is set, or says why it can't be connected now: the Local
/// Model Gateway isn't running, or Offline Lock is on. Nothing is shown once
/// the key is set, or until the Local Model Gateway has been asked.
class ConnectOpenRouterPrompt extends StatefulWidget {
  const ConnectOpenRouterPrompt({super.key});

  @override
  State<ConnectOpenRouterPrompt> createState() => _ConnectOpenRouterPromptState();
}

class _ConnectOpenRouterPromptState extends State<ConnectOpenRouterPrompt> {
  bool _started = false;
  bool _asked = false;
  bool _asking = false;
  String? _message;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // After this frame: asking tells the whole app what it finds.
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_ask()));
  }

  Future<void> _ask() async {
    if (!mounted || _asking) return;
    setState(() => _asking = true);
    await AppScope.of(context).refreshLocalModelGateway();
    if (!mounted) return;
    setState(() {
      _asking = false;
      _asked = true;
    });
  }

  void _ended(String? message, {required bool connected}) {
    if (!mounted) return;
    setState(() => _message = connected ? null : message);
    if (connected && message != null) showMockSnack(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final key = state.providerKey(ProviderKey.openRouter);
    if (!_asked || (key?.isSet ?? false)) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;
    final gateway = state.localModelGatewayCheck;
    final down = gateway?.status == CheckStatus.fail;

    final String why;
    final Widget action;
    if (down || key == null) {
      why = down
          ? "OpenRouter can't be connected now: its key is kept by your Local Model Gateway. ${gateway!.message}"
          : "OpenRouter can't be connected now: your Local Model Gateway did not say which keys it has.";
      action = Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          Tooltip(
            message: 'Checks the Local Model Gateway and helps you start or install it',
            child: FilledButton.icon(
              key: const Key('ow-connect-doctor'),
              onPressed: () => state.openDoctor(focus: DoctorCheckIds.localModelGateway),
              icon: const Icon(Icons.health_and_safety_outlined, size: 18),
              label: const Text('Open Local Device Doctor'),
            ),
          ),
          TextButton(
            key: const Key('ow-connect-retry'),
            onPressed: _asking ? null : _ask,
            child: const Text('Check again'),
          ),
        ],
      );
    } else if (state.offlineLock) {
      why = "OpenRouter can't be connected now: Offline Lock is on, which blocks every external network call.";
      action = Tooltip(
        message: 'Shows what Offline Lock blocks, and turns it off',
        child: OutlinedButton.icon(
          key: const Key('ow-connect-offline-lock'),
          onPressed: () => showStatusItem(context, 'offline-lock'),
          icon: const Icon(Icons.lock_outline, size: 18),
          label: const Text('Offline Lock…'),
        ),
      );
    } else {
      why = key.status == 'rejected'
          ? 'OpenRouter refused your key. Connect it again to consult these models.'
          : 'You can search and add models now. To consult them, connect your OpenRouter account.';
      action = ConnectOpenRouter(onMessage: _ended);
    }
    return Container(
      key: const Key('ow-connect-prompt'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // The ? follows the text, not the far edge of the box.
              Flexible(child: Text(why, key: const Key('ow-connect-why'))),
              const SizedBox(width: 4),
              apiKeysHelp(key: 'ow-connect-help'),
            ],
          ),
          const SizedBox(height: 8),
          action,
          if (_message case final m?) ...[
            const SizedBox(height: 6),
            Text(m, key: const Key('ow-connect-message'), style: small),
          ],
        ],
      ),
    );
  }
}
