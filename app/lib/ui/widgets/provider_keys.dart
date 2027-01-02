import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../state/app_state.dart';
import '../links.dart';
import 'common.dart';

/// The hosted-model keys (D124): OpenRouter, which reaches every hosted
/// model, and each frontier provider's own key, which reaches that
/// provider's models directly so its credits pay for them. Each key is
/// checked with its provider and kept only on the Local Model Gateway.
/// OpenRouter can also be connected with OAuth, so its key is never pasted.
class ProviderKeysEditor extends StatefulWidget {
  const ProviderKeysEditor({super.key, this.pollInterval = const Duration(seconds: 2)});

  /// How often a connection to OpenRouter is asked about while it waits.
  final Duration pollInterval;

  @override
  State<ProviderKeysEditor> createState() => _ProviderKeysEditorState();
}

class _ProviderKeysEditorState extends State<ProviderKeysEditor> {
  final _fields = <String, TextEditingController>{};
  final _busy = <String>{};
  final _messages = <String, String>{};
  bool _loaded = false;

  /// The OpenRouter connection under way: its `state` and the URL to open.
  ({String url, String state})? _connecting;
  Timer? _poll;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    AppScope.of(context).refreshProviderKeys();
  }

  @override
  void dispose() {
    _poll?.cancel();
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _field(String id) => _fields.putIfAbsent(id, TextEditingController.new);

  Future<void> _save(ProviderKey p, {bool remove = false}) async {
    final state = AppScope.of(context);
    final key = remove ? '' : _field(p.id).text.trim();
    if (!remove && key.isEmpty) return;
    setState(() {
      _busy.add(p.id);
      _messages.remove(p.id);
    });
    try {
      final accepted = await state.setProviderKey(p.id, key);
      _field(p.id).clear();
      _messages[p.id] = remove
          ? 'Removed.'
          : accepted
          ? 'Accepted by ${p.label} and kept on your Local Model Gateway.'
          : '${p.label} refused this key. Check it and try again.';
    } on OfflineLockedException {
      _messages[p.id] = 'Offline Lock is on, so the key cannot be checked.';
    } on LocalModelGatewayException catch (e) {
      _messages[p.id] = e.message;
    } catch (e) {
      _messages[p.id] = '$e';
    } finally {
      if (mounted) setState(() => _busy.remove(p.id));
    }
  }

  static const _or = ProviderKey.openRouter;

  /// Starts connecting OpenRouter: the Local Model Gateway returns
  /// OpenRouter's authorization URL, which opens in the browser; this row
  /// then asks how it is going until it ends.
  Future<void> _connect() async {
    final state = AppScope.of(context);
    _stopConnecting();
    setState(() {
      _busy.add(_or);
      _messages.remove(_or);
    });
    try {
      final connection = await state.connectOpenRouter();
      if (!mounted) return;
      setState(() => _connecting = connection);
      await urlOpener(connection.url);
      _poll = Timer.periodic(widget.pollInterval, (_) => _ask());
    } on OfflineLockedException {
      _messages[_or] = 'Offline Lock is on, so OpenRouter cannot be connected.';
    } on LocalModelGatewayException catch (e) {
      _messages[_or] = e.message;
    } catch (e) {
      _messages[_or] = '$e';
    } finally {
      if (mounted) setState(() => _busy.remove(_or));
    }
  }

  bool _asking = false;

  Future<void> _ask() async {
    final connection = _connecting;
    if (connection == null || _asking) return;
    _asking = true;
    try {
      final progress = await AppScope.of(context).openRouterConnectProgress(connection.state);
      if (!mounted || _connecting != connection || progress.waiting) return;
      _stopConnecting();
      setState(
        () => _messages[_or] = progress.connected
            ? 'Connected. OpenRouter made a key named Alembra, kept on your Local Model Gateway.'
            : progress.message ?? 'OpenRouter was not connected. Try again.',
      );
    } catch (_) {
      // The Local Model Gateway may be restarting; ask again next time.
    } finally {
      _asking = false;
    }
  }

  void _stopConnecting() {
    _poll?.cancel();
    _poll = null;
    if (_connecting != null && mounted) setState(() => _connecting = null);
  }

  Widget _connectOpenRouter(ProviderKey p) {
    final small = Theme.of(context).textTheme.bodySmall;
    final connecting = _connecting;
    if (connecting != null) {
      return Row(
        key: const Key('openrouter-connecting'),
        children: [
          const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Waiting for you to approve Alembra at OpenRouter, in your browser. This page updates by itself.',
              style: small,
            ),
          ),
          TextButton(
            key: const Key('openrouter-connect-reopen'),
            onPressed: () => urlOpener(connecting.url),
            child: const Text('Open OpenRouter again'),
          ),
          TextButton(
            key: const Key('openrouter-connect-cancel'),
            onPressed: _stopConnecting,
            child: const Text('Cancel'),
          ),
        ],
      );
    }
    return Row(
      children: [
        Tooltip(
          message:
              'Opens OpenRouter in your browser: sign in or sign up, approve Alembra, and OpenRouter makes a key '
              'that goes straight to your Local Model Gateway. Nothing to copy or paste.',
          child: FilledButton.icon(
            key: const Key('openrouter-connect'),
            onPressed: _busy.contains(_or) ? null : _connect,
            icon: const Icon(Icons.link, size: 18),
            label: Text(p.isSet ? 'Connect OpenRouter again' : 'Connect OpenRouter'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text('or paste a key below.', style: small)),
      ],
    );
  }

  String _status(ProviderKey p) => switch (p.status) {
    'set' => p.checkedAt == null ? 'Set' : 'Set · checked ${formatAgo(p.checkedAt!)}',
    'rejected' => 'Refused by ${p.label}',
    _ => 'Not set',
  };

  Widget _row(ProviderKey p) {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;
    final openRouter = p.id == ProviderKey.openRouter;
    final busy = _busy.contains(p.id);
    return Padding(
      key: ValueKey('provider-key-row-${p.id}'),
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(p.label, style: theme.textTheme.titleSmall),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _status(p),
                  key: ValueKey('provider-key-status-${p.id}'),
                  style: small?.copyWith(color: p.status == 'rejected' ? theme.colorScheme.error : null),
                ),
              ),
              if (p.keyUrl.isNotEmpty)
                TextButton.icon(
                  key: ValueKey('provider-key-get-${p.id}'),
                  onPressed: () => urlOpener(p.keyUrl),
                  icon: const Icon(Icons.open_in_new, size: 14),
                  label: Text('Get your ${p.label} key'),
                ),
            ],
          ),
          Text(
            openRouter
                ? 'Reaches every hosted model, open-weight and frontier, with one key and one bill.'
                : "Reaches ${p.label}'s models directly, so your ${p.label} credits pay for them.",
            style: small,
          ),
          if (openRouter) ...[const SizedBox(height: 8), _connectOpenRouter(p)],
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: ValueKey('provider-key-${p.id}'),
                  controller: _field(p.id),
                  obscureText: true,
                  enabled: !busy,
                  decoration: InputDecoration(
                    labelText: p.isSet ? 'Replace the ${p.label} key' : '${p.label} API key',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _save(p),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: ValueKey('provider-key-save-${p.id}'),
                onPressed: busy || _field(p.id).text.trim().isEmpty ? null : () => _save(p),
                child: busy
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Check and save'),
              ),
              if (p.status != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  key: ValueKey('provider-key-remove-${p.id}'),
                  tooltip: 'Remove the ${p.label} key from your Local Model Gateway',
                  onPressed: busy ? null : () => _save(p, remove: true),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ],
          ),
          if (_messages[p.id] case final m?) ...[
            const SizedBox(height: 4),
            Text(m, key: ValueKey('provider-key-message-${p.id}'), style: small),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final small = Theme.of(context).textTheme.bodySmall;
    final keys = state.providerKeys;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Each frontier model is reached directly with its provider's key when you have one, so your credits with "
          'that provider pay for it; every other hosted model goes through OpenRouter. Keys are checked with their '
          'provider and kept only on your Local Model Gateway, never in Firestore or this app.',
          style: small,
        ),
        const SizedBox(height: 12),
        if (keys.isEmpty)
          Text(
            'Start your Local Model Gateway to set hosted model keys.',
            key: const Key('provider-keys-unavailable'),
            style: small,
          )
        else
          for (final p in keys) _row(p),
      ],
    );
  }
}
