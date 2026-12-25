import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/repositories.dart';
import '../../domain/models.dart';
import '../../state/app_state.dart';
import '../links.dart';
import '../settings_dialog.dart';
import '../widgets/common.dart';

/// Panel 3 in the Model Inventory view: the Local Device Doctor, which checks
/// that this machine can run On Device Knowledge Cloud models and offers a fix
/// for each problem (SDLC/3-Construction/OnDeviceModel_TaskList.md, A2).
/// The Local Model Gateway is checked first, by the client, because every other
/// check runs through it. No fix runs a shell command silently.
class LocalDeviceDoctor extends StatelessWidget {
  const LocalDeviceDoctor({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final device = state.localModelGateway?.deviceName;
    return Column(
      children: [
        PanelHeader(
          title: 'Local Device Doctor',
          subtitle: device == null ? 'This machine' : 'This machine: $device',
          actions: [
            if (state.doctorSimulator != null)
              IconButton(
                key: const Key('doctor-simulate'),
                tooltip: 'Simulate other results (sample data)',
                icon: const Icon(Icons.science_outlined, size: 18),
                onPressed: () => _showSimulator(context),
              ),
            TextButton.icon(
              key: const Key('doctor-run'),
              onPressed: state.doctorRunning ? null : state.runDoctor,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Run again'),
            ),
          ],
        ),
        Expanded(
          child: DetailBody(
            children: [
              _Summary(state),
              for (final c in state.doctorChecks) _CheckRow(key: ValueKey('check-${c.id}'), check: c),
            ],
          ),
        ),
      ],
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary(this.state);

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final String text;
    if (state.doctorRunning || state.doctorChecks.isEmpty) {
      text = 'Checking this machine…';
    } else {
      int count(CheckStatus s) => state.doctorChecks.where((c) => c.status == s).length;
      final fails = count(CheckStatus.fail);
      final warns = count(CheckStatus.warn);
      String n(int k, String word) => '$k $word${k == 1 ? '' : 's'}';
      text = switch ((fails, warns)) {
        (0, 0) => 'Ready: every check passed.',
        (0, final w) => '${n(w, 'warning')}. On Device models will work.',
        (final f, 0) => '${n(f, 'problem')} to fix.',
        (final f, final w) => '${n(f, 'problem')} to fix, and ${n(w, 'warning')}.',
      };
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          if (state.doctorRunning) ...[
            const SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(text, key: const Key('doctor-summary'), style: theme.textTheme.titleSmall),
          ),
        ],
      ),
    );
  }
}

/// One line naming what stops On Device models from working on this device,
/// with a link to its row in the Local Device Doctor (step A3).
class DeviceBlockerLine extends StatelessWidget {
  const DeviceBlockerLine({super.key, required this.check});

  final DoctorCheck check;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        CheckShape(check.status, size: 14),
        Text('${check.label}: ${check.measured}.', style: theme.textTheme.bodyMedium),
        if (check.remediationId == Remediations.startOllama) _StartOllamaButton(key: const Key('blocker-start-ollama')),
        TextButton(
          key: const Key('blocker-open-doctor'),
          onPressed: () => AppScope.of(context).openDoctor(focus: check.id),
          child: const Text('Open the Local Device Doctor'),
        ),
      ],
    );
  }
}

/// A check's status shape (D40): pass a solid circle, warn a solid triangle,
/// fail a solid square, skipped an empty circle; all in the text color.
class CheckShape extends StatelessWidget {
  const CheckShape(this.status, {super.key, this.size = 18});

  final CheckStatus status;
  final double size;

  @override
  Widget build(BuildContext context) {
    final key = ValueKey('shape-${status.name}');
    return switch (status) {
      CheckStatus.pass => Icon(Icons.circle, key: key, size: size),
      CheckStatus.warn => SolidTriangle(key: key, size: size),
      CheckStatus.fail => Icon(Icons.square, key: key, size: size),
      CheckStatus.skipped => Icon(Icons.circle_outlined, key: key, size: size),
    };
  }
}

extension CheckStatusLabel on CheckStatus {
  String get label => switch (this) {
    CheckStatus.pass => 'Pass',
    CheckStatus.warn => 'Warning',
    CheckStatus.fail => 'Problem',
    CheckStatus.skipped => 'Skipped',
  };
}

class _CheckRow extends StatefulWidget {
  const _CheckRow({super.key, required this.check});

  final DoctorCheck check;

  @override
  State<_CheckRow> createState() => _CheckRowState();
}

class _CheckRowState extends State<_CheckRow> {
  DoctorCheck get check => widget.check;

  @override
  void initState() {
    super.initState();
    // Opened from a problem elsewhere: bring its row into view.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && AppScope.of(context).doctorFocus == check.id) {
        Scrollable.ensureVisible(context, duration: const Duration(milliseconds: 200));
      }
    });
  }

  /// The optional token and key keep their actions when they pass, so the
  /// user can change the token or copy the key.
  bool get _showFix =>
      check.remediationId != null &&
      (check.status != CheckStatus.pass ||
          check.remediationId == Remediations.setHfToken ||
          check.remediationId == Remediations.copySshKey);

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final busy = state.doctorBusy.contains(check.id) || state.doctorRunning;
    final focused = state.doctorFocus == check.id;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      color: theme.colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        side: focused
            ? BorderSide(color: theme.colorScheme.primary, width: 2)
            : BorderSide(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Tooltip(message: check.status.label, child: CheckShape(check.status)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(check.label, style: theme.textTheme.titleSmall),
                      const SizedBox(height: 2),
                      Text(check.measured, style: theme.textTheme.bodyMedium),
                      const SizedBox(height: 2),
                      Text(
                        check.message,
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                if (busy && state.doctorBusy.contains(check.id))
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                else
                  IconButton(
                    key: ValueKey('recheck-${check.id}'),
                    tooltip: 'Re-check',
                    icon: const Icon(Icons.refresh, size: 18),
                    onPressed: busy ? null : () => state.recheck(check.id),
                  ),
              ],
            ),
            if (_showFix)
              Padding(
                padding: const EdgeInsets.only(left: 30, top: 8, right: 8),
                child: _Fix(check: check),
              ),
            if (check.updateVersion case final version?)
              Padding(
                padding: const EdgeInsets.only(left: 30, top: 8, right: 8),
                child: _UpdateOllama(version: version),
              ),
          ],
        ),
      ),
    );
  }
}

const _ollamaFaq = 'https://github.com/ollama/ollama/blob/main/docs/faq.md';

/// The fix for a check, by its remediation id.
class _Fix extends StatelessWidget {
  const _Fix({required this.check});

  final DoctorCheck check;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final busy = state.doctorBusy.contains(check.id);
    return switch (check.remediationId) {
      Remediations.startLocalModelGateway when state.canStartLocalModelGateway => _Actions([
        FilledButton.icon(
          key: const Key('fix-start-local-model-gateway'),
          onPressed: busy ? null : state.startLocalModelGateway,
          icon: const Icon(Icons.play_arrow, size: 16),
          label: const Text('Start Local Model Gateway'),
        ),
      ]),
      Remediations.startLocalModelGateway || Remediations.installLocalModelGateway => const _InstallLocalModelGateway(),
      Remediations.updateLocalModelGateway when state.localModelGatewayMismatch != null => _Actions([
        FilledButton.icon(
          key: const Key('fix-update-local-model-gateway'),
          onPressed: () => showLocalModelGatewayMismatch(context, state.localModelGatewayMismatch!),
          icon: const Icon(Icons.help_outline, size: 16),
          label: const Text('How to fix this'),
        ),
      ]),
      Remediations.allowLocalNetwork => const _Steps(
        key: Key('fix-allow-local-network'),
        intro: 'Allow alembra.org to reach this computer:',
        steps: [
          'Click the icon at the left of the address bar.',
          'Open Site settings and set Local network access to Allow.',
          'Come back and choose Re-check.',
        ],
      ),
      Remediations.setLocalModelGatewayUrl => _Actions([
        FilledButton.icon(
          key: const Key('fix-open-settings'),
          onPressed: () => showSettingsDialog(context),
          icon: const Icon(Icons.settings_outlined, size: 16),
          label: const Text('Open Settings'),
        ),
      ]),
      Remediations.startOllama => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Actions([_StartOllamaButton(key: Key('fix-start-ollama'))]),
          const SizedBox(height: 8),
          const _Command(label: 'If Ollama runs as a system service', command: 'sudo systemctl start ollama'),
          // Updating already shows the installer.
          if (check.updateVersion == null) const _InstallOllama(),
        ],
      ),
      Remediations.installOllama => const _InstallOllama(),
      Remediations.bindLoopback => const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Command(label: 'Edit the Ollama service', command: 'sudo systemctl edit ollama'),
          _Command(
            label: 'Add this line under [Service], then restart Ollama',
            command: 'Environment="OLLAMA_HOST=127.0.0.1"',
          ),
          _Link(label: 'Ollama FAQ: exposing Ollama on the network', url: _ollamaFaq),
        ],
      ),
      Remediations.installGpuDriver => const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Command(label: 'Ubuntu: install the recommended NVIDIA driver', command: 'sudo ubuntu-drivers install'),
          _Link(
            label: 'Ollama GPU support (NVIDIA, AMD, Apple)',
            url: 'https://github.com/ollama/ollama/blob/main/docs/gpu.md',
          ),
        ],
      ),
      Remediations.diskPath => const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Note(
            'Ollama keeps models in ~/.ollama/models unless OLLAMA_MODELS points elsewhere. '
            'To use a larger disk, set it for the Ollama service and restart Ollama.',
          ),
          _Command(
            label: 'Add under [Service] (sudo systemctl edit ollama)',
            command: 'Environment="OLLAMA_MODELS=/data/ollama/models"',
          ),
          _Link(label: 'Ollama FAQ: where models are stored', url: _ollamaFaq),
        ],
      ),
      Remediations.setHfToken => _Actions([
        FilledButton.tonalIcon(
          key: const Key('fix-set-token'),
          onPressed: busy ? null : () => _showTokenDialog(context),
          icon: const Icon(Icons.key_outlined, size: 16),
          label: Text(check.status == CheckStatus.pass ? 'Change token' : 'Set token'),
        ),
        TextButton.icon(
          key: const Key('fix-create-token'),
          onPressed: () => _showCreateTokenGuide(context),
          icon: const Icon(Icons.help_outline, size: 16),
          label: const Text('Create a token'),
        ),
      ]),
      Remediations.copySshKey => _Actions([
        FilledButton.tonalIcon(
          key: const Key('fix-copy-key'),
          onPressed: () async {
            final key = await state.services.onDevice.ollamaPublicKey();
            if (key == null) {
              if (context.mounted) showMockSnack(context, 'Ollama has no public key yet.');
              return;
            }
            await Clipboard.setData(ClipboardData(text: key));
            if (context.mounted) showMockSnack(context, 'Public key copied. Add it in your Hugging Face SSH keys.');
          },
          icon: const Icon(Icons.copy, size: 16),
          label: const Text('Copy public key'),
        ),
        const _Link(label: 'Hugging Face SSH keys', url: 'https://huggingface.co/settings/keys'),
      ]),
      _ => const SizedBox.shrink(),
    };
  }
}

class _Actions extends StatelessWidget {
  const _Actions(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) =>
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: children);
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(text, style: Theme.of(context).textTheme.bodySmall),
  );
}

class _Steps extends StatelessWidget {
  const _Steps({super.key, required this.intro, required this.steps});

  final String intro;
  final List<String> steps;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(intro, style: style),
        for (final (i, s) in steps.indexed)
          Padding(
            padding: const EdgeInsets.only(left: 8, top: 2),
            child: Text('${i + 1}. $s', style: style),
          ),
      ],
    );
  }
}

/// A command the user copies and runs themselves.
class _Command extends StatelessWidget {
  const _Command({required this.label, required this.command});

  final String label;
  final String command;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.bodySmall),
          const SizedBox(height: 2),
          Container(
            padding: const EdgeInsets.only(left: 10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                Expanded(
                  child: SelectableText(command, style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace')),
                ),
                IconButton(
                  key: ValueKey('copy-$command'),
                  tooltip: 'Copy',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.copy, size: 14),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: command));
                    if (context.mounted) showMockSnack(context, 'Command copied.');
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Link extends StatelessWidget {
  const _Link({required this.label, required this.url});

  final String label;
  final String url;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    key: ValueKey('link-$url'),
    onPressed: () => urlOpener(url),
    icon: const Icon(Icons.open_in_new, size: 14),
    label: Text(label),
  );
}

/// Starts Ollama through the Local Model Gateway, in the Doctor and on the
/// device blocker line.
class _StartOllamaButton extends StatelessWidget {
  const _StartOllamaButton({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final busy = state.doctorBusy.contains(DoctorCheckIds.ollama);
    return FilledButton.icon(
      onPressed: busy
          ? null
          : () async {
              final error = await state.startOllama();
              if (error != null && context.mounted) showMockSnack(context, error);
            },
      icon: busy
          ? const SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.play_arrow, size: 16),
      label: const Text('Start Ollama'),
    );
  }
}

/// A newer Ollama is available. The Local Model Gateway updates it after the
/// user confirms; installing asks for the user's password where the system
/// requires it, so nothing runs silently.
class _UpdateOllama extends StatelessWidget {
  const _UpdateOllama({required this.version});

  final String version;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;
    final progress = state.ollamaUpdate;
    if (progress != null) {
      final label = switch (progress.phase) {
        OllamaUpdatePhase.stopping => 'Stopping Ollama…',
        OllamaUpdatePhase.downloading => 'Downloading Ollama $version · ${((progress.fraction ?? 0) * 100).round()}%',
        OllamaUpdatePhase.installing => 'Installing Ollama $version… Your computer may ask for your password.',
        OllamaUpdatePhase.starting => 'Starting Ollama $version…',
        OllamaUpdatePhase.done => 'Ollama $version is running.',
      };
      return Column(
        key: const Key('ollama-update-progress'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: small),
          const SizedBox(height: 6),
          SizedBox(width: 360, child: LinearProgressIndicator(value: progress.fraction)),
        ],
      );
    }
    final downloading = state.pulls.isNotEmpty;
    final error = state.ollamaUpdateError;
    return Column(
      key: const Key('fix-update-ollama'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (error != null) ...[
          Row(
            key: const Key('ollama-update-error'),
            children: [
              const CheckShape(CheckStatus.fail, size: 12),
              const SizedBox(width: 8),
              Expanded(child: Text(error, style: small)),
            ],
          ),
          const SizedBox(height: 8),
        ],
        _Actions([
          FilledButton.tonalIcon(
            key: const Key('update-ollama'),
            onPressed: downloading ? null : () => _confirmUpdate(context, version),
            icon: const Icon(Icons.system_update_alt, size: 16),
            label: Text(error == null ? 'Update to Ollama $version' : 'Try again'),
          ),
          _Link(label: 'What\'s new in $version', url: 'https://github.com/ollama/ollama/releases/tag/v$version'),
        ]),
        if (downloading) const _Note('Wait for model downloads to finish: updating stops Ollama.'),
        // The manual way, when the update did not finish.
        if (error != null) ...[
          const SizedBox(height: 8),
          const _Command(
            label: 'Or update it yourself on Linux',
            command: 'curl -fsSL https://ollama.com/install.sh | sh',
          ),
          const _Link(label: 'Download Ollama for macOS or Windows', url: 'https://ollama.com/download'),
        ],
      ],
    );
  }
}

Future<void> _confirmUpdate(BuildContext context, String version) async {
  final state = AppScope.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const Key('confirm-update-ollama'),
      title: Text('Update to Ollama $version?'),
      content: const SizedBox(
        width: 440,
        child: Text(
          'The Local Model Gateway stops Ollama, downloads and installs the new version, and starts it again. '
          'It takes a minute or two. On Device responses in progress stop; your models and settings are kept.\n\n'
          'Your computer may ask for your password to install it.',
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          key: const Key('confirm-update'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Update'),
        ),
      ],
    ),
  );
  if (ok ?? false) state.updateOllama();
}

class _InstallOllama extends StatelessWidget {
  const _InstallOllama();

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _Command(label: 'Not installed, or too old? Linux', command: 'curl -fsSL https://ollama.com/install.sh | sh'),
      _Link(label: 'Download Ollama for macOS or Windows', url: 'https://ollama.com/download'),
    ],
  );
}

/// The Windows install command the Doctor and the install page show.
const windowsInstallCommand = 'irm https://alembra.org/local-model-gateway/install.ps1 | iex';

/// Web: the Local Model Gateway is installed once, because a web page cannot start
/// programs (G1). The desktop app bundles it instead.
class _InstallLocalModelGateway extends StatelessWidget {
  const _InstallLocalModelGateway();

  @override
  Widget build(BuildContext context) => const Column(
    key: Key('fix-install-local-model-gateway'),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _Note(
        'Install the Local Model Gateway once on this computer; it then starts when you log in. '
        'Run the same command again to update it. If it is installed, start it and choose Re-check.',
      ),
      _Command(
        label: 'Linux and macOS (Apple silicon)',
        command: 'curl -fsSL https://alembra.org/local-model-gateway/install.sh | sh',
      ),
      _Command(label: 'Windows (PowerShell)', command: windowsInstallCommand),
      _Link(label: 'Local Model Gateway download page', url: 'https://alembra.org/local-model-gateway/'),
    ],
  );
}

/// Hugging Face's new-token page, with Read chosen.
const _hfNewTokenUrl = 'https://huggingface.co/settings/tokens/new?tokenType=read';

/// Walks the user through creating a read-only token on Hugging Face, then
/// hands over to the token dialog.
Future<void> _showCreateTokenGuide(BuildContext context) async {
  final setToken = await showDialog<bool>(context: context, builder: (_) => const _CreateTokenGuide());
  if ((setToken ?? false) && context.mounted) await _showTokenDialog(context);
}

class _CreateTokenGuide extends StatelessWidget {
  const _CreateTokenGuide();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget step(int n, String title, {String? detail, Widget? action}) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 11,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
            child: Text('$n', style: theme.textTheme.labelMedium),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(title, style: theme.textTheme.bodyMedium),
                ),
                if (detail != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      detail,
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
                if (action != null) Padding(padding: const EdgeInsets.only(top: 8), child: action),
              ],
            ),
          ),
        ],
      ),
    );
    return AlertDialog(
      key: const Key('create-token-guide'),
      title: const Text('Create a Hugging Face token'),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'A read-only token lets the Local Model Gateway download gated models, such as Llama and Gemma. '
              'It cannot change anything in your Hugging Face account.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            step(
              1,
              'Open Hugging Face in your browser and sign in.',
              detail: 'No account yet? Sign up there; it is free.',
              action: FilledButton.tonalIcon(
                key: const Key('guide-open-hf'),
                onPressed: () => urlOpener(_hfNewTokenUrl),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: const Text('Open Hugging Face'),
              ),
            ),
            step(2, 'Choose Read as the token type, and name it Alembra.', detail: 'Read is all Alembra needs.'),
            step(
              3,
              'Choose Create token, then copy the token.',
              detail: 'It starts with hf_. Hugging Face shows it only once.',
            ),
            step(4, 'Come back here and choose Set token, then paste it.'),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton.icon(
          key: const Key('guide-set-token'),
          onPressed: () => Navigator.pop(context, true),
          icon: const Icon(Icons.key_outlined, size: 16),
          label: const Text('Set token'),
        ),
      ],
    );
  }
}

Future<void> _showTokenDialog(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) => AppScope(state: AppScope.of(context), child: const _TokenDialog()),
);

/// Sends a Hugging Face token to the Local Model Gateway, which validates and keeps
/// it. The client never stores it and never sees it again (G6).
class _TokenDialog extends StatefulWidget {
  const _TokenDialog();

  @override
  State<_TokenDialog> createState() => _TokenDialogState();
}

class _TokenDialogState extends State<_TokenDialog> {
  final _token = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _token.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final state = AppScope.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final valid = await state.setHfToken(_token.text.trim());
      if (!mounted) return;
      if (valid) {
        Navigator.pop(context);
        showMockSnack(context, 'Token validated and kept by the Local Model Gateway.');
        return;
      }
      setState(() => _error = 'Hugging Face rejected this token.');
    } on OfflineLockedException {
      setState(() => _error = 'Offline Lock is on, so the token cannot be validated with Hugging Face.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const Key('hf-token-dialog'),
    title: const Text('Hugging Face token'),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'A read-only token lets the Local Model Gateway download gated models. It is validated with Hugging Face '
            'and kept only by the Local Model Gateway, never in Firestore or this app.',
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('hf-token-field'),
            controller: _token,
            obscureText: true,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Token',
              hintText: 'hf_…',
              errorText: _error,
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (_) => _save(),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(
        key: const Key('hf-token-save'),
        onPressed: _saving ? null : _save,
        child: const Text('Validate and save'),
      ),
    ],
  );
}

Future<void> _showSimulator(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) => AppScope(state: AppScope.of(context), child: const _Simulator()),
);

/// The UX review build's simulator: shows the web or desktop version and
/// makes each check report any result, so every state can be reviewed.
class _Simulator extends StatelessWidget {
  const _Simulator();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final sim = state.doctorSimulator!;
    Widget row(String label, Widget control) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          SizedBox(width: 200, child: Text(label)),
          Expanded(child: control),
        ],
      ),
    );
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) => AlertDialog(
        key: const Key('doctor-simulator'),
        title: const Text('Simulate (sample data)'),
        content: SizedBox(
          width: 720,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                row(
                  'Platform',
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: true, label: Text('Web'), icon: Icon(Icons.public, size: 16)),
                      ButtonSegment(value: false, label: Text('Desktop'), icon: Icon(Icons.computer, size: 16)),
                    ],
                    selected: {state.onWeb},
                    onSelectionChanged: (v) => state.simulatePlatform(web: v.single),
                  ),
                ),
                row(
                  DoctorCheckIds.label(DoctorCheckIds.localModelGateway),
                  SegmentedButton<LocalModelGatewayState>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: LocalModelGatewayState.running, label: Text('Running')),
                      ButtonSegment(value: LocalModelGatewayState.stopped, label: Text('Stopped')),
                      ButtonSegment(value: LocalModelGatewayState.localNetworkDenied, label: Text('Blocked')),
                    ],
                    selected: {sim.localModelGatewayState},
                    onSelectionChanged: (v) => state.simulateLocalModelGateway(v.single),
                  ),
                ),
                row(
                  'Ollama update',
                  SegmentedButton<String>(
                    key: const Key('sim-ollama-update'),
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'available', label: Text('Available')),
                      ButtonSegment(value: 'refused', label: Text('Install refused')),
                      ButtonSegment(value: 'current', label: Text('Up to date')),
                    ],
                    selected: {
                      !sim.ollamaUpdateAvailable
                          ? 'current'
                          : sim.refuseOllamaUpdate
                          ? 'refused'
                          : 'available',
                    },
                    onSelectionChanged: (v) =>
                        state.simulateOllamaUpdate(available: v.single != 'current', refused: v.single == 'refused'),
                  ),
                ),
                row(
                  'Smoke test',
                  SegmentedButton<bool>(
                    key: const Key('sim-smoke-test'),
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: false, label: Text('Passes')),
                      ButtonSegment(value: true, label: Text('Does not stop')),
                    ],
                    selected: {sim.failSmokeTest},
                    onSelectionChanged: (v) => state.simulateSmokeTestFailure(v.single),
                  ),
                ),
                row(
                  'On Device answers',
                  SegmentedButton<String>(
                    key: const Key('sim-on-device-failure'),
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'none', label: Text('Answer')),
                      ButtonSegment(value: 'outOfMemory', label: Text('Out of memory')),
                      ButtonSegment(value: 'timeout', label: Text('Timeout')),
                      ButtonSegment(value: 'template', label: Text('Template error')),
                    ],
                    selected: {sim.onDeviceFailure?.name ?? 'none'},
                    onSelectionChanged: (v) =>
                        state.simulateOnDeviceFailure(ResponseFailure.values.asNameMap()[v.single]),
                  ),
                ),
                for (final id in DoctorCheckIds.all)
                  row(
                    DoctorCheckIds.label(id),
                    SegmentedButton<CheckStatus>(
                      key: ValueKey('sim-$id'),
                      showSelectedIcon: false,
                      segments: [
                        for (final s in CheckStatus.values)
                          ButtonSegment(value: s, label: Text(s.label), icon: CheckShape(s, size: 12)),
                      ],
                      selected: {sim.simulatedStatus(id)},
                      onSelectionChanged: (v) => state.simulateCheck(id, v.single),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
      ),
    );
  }
}

/// Where alembra.org offers the desktop app.
const _downloadUrl = 'https://alembra.org/#download';

/// Explains a [LocalModelGatewayMismatch] and how to resolve it, which depends
/// on where the Local Model Gateway came from: the bundle of a build from
/// source, the bundle of a release, or a copy installed on its own.
Future<void> showLocalModelGatewayMismatch(BuildContext context, LocalModelGatewayMismatch mismatch) {
  AppScope.of(context).markLocalModelGatewayMismatchExplained(mismatch);
  return showDialog<void>(
    context: context,
    builder: (_) => LocalModelGatewayMismatchDialog(mismatch: mismatch),
  );
}

class LocalModelGatewayMismatchDialog extends StatelessWidget {
  const LocalModelGatewayMismatchDialog({super.key, required this.mismatch, this.platform});

  final LocalModelGatewayMismatch mismatch;

  /// The desktop platform whose commands to show; null follows this one.
  final TargetPlatform? platform;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final m = mismatch;
    final windows = (platform ?? defaultTargetPlatform) == TargetPlatform.windows;
    final os = switch (platform ?? defaultTargetPlatform) {
      TargetPlatform.windows => 'windows',
      TargetPlatform.macOS => 'macos',
      _ => 'linux',
    };
    final who = 'The Local Model Gateway at ${m.url} (version ${m.info.version})';
    final List<Widget> body = switch (m) {
      _ when !m.gatewayOutOfDate && state.onWeb => [
        _Note('$who is newer than this page of Alembra.'),
        const _Note('Reload the page to get the latest Alembra, then choose Re-check.'),
      ],
      _ when !m.gatewayOutOfDate && m.builtFromSource => [
        _Note('$who is newer than this copy of Alembra, which was built from source.'),
        const _Note('Close Alembra, bring your copy of the source up to date, and build Alembra again:'),
        const _Command(label: 'Update the source', command: 'git pull'),
        _Command(label: 'Build Alembra again and start it', command: _buildCommand(os)),
      ],
      _ when !m.gatewayOutOfDate => [
        _Note('$who is newer than this copy of Alembra.'),
        const _Note('Close Alembra, install the latest Alembra from alembra.org, and open it again.'),
        const _Link(label: 'Download Alembra', url: _downloadUrl),
      ],
      _ when m.startedByApp && m.builtFromSource => [
        _Note(
          '$who is older than this copy of Alembra needs, so On Device models cannot answer. '
          'Alembra was built from source, and a build copies the Local Model Gateway that gateway/dist '
          'held at the time, which was packaged from older source.',
        ),
        const _Note(
          'Close Alembra, package the Local Model Gateway again from the same source, and build Alembra again:',
        ),
        _Command(
          label: 'Package the Local Model Gateway (in the repository folder)',
          command: windows
              ? r'cd gateway; .venv\Scripts\python packaging\build.py; cd ..'
              : 'cd gateway && .venv/bin/python packaging/build.py && cd ..',
        ),
        _Command(label: 'Build Alembra again and start it', command: _buildCommand(os)),
        if (os == 'linux') ...[
          const _Note(
            'Or run the launcher, which packages the Local Model Gateway again whenever its source has changed, '
            'then builds and starts Alembra:',
          ),
          const _Command(
            label: 'Package if needed, build and start (in the repository folder)',
            command: 'bin/alembra.sh',
          ),
        ],
      ],
      _ when m.startedByApp => [
        _Note(
          '$who came with this copy of Alembra but is older than it needs, so On Device models cannot answer. '
          'The installation is incomplete.',
        ),
        const _Note('Close Alembra, install it again from alembra.org, and open it again.'),
        const _Link(label: 'Download Alembra', url: _downloadUrl),
      ],
      _ => [
        _Note(
          '$who is older than this copy of Alembra needs, so On Device models cannot answer. '
          'It was installed on its own, so it does not update with Alembra.',
        ),
        const _InstallLocalModelGateway(),
        if (!state.onWeb)
          const _Note(
            'Or let Alembra start the Local Model Gateway it comes with: clear the Local Model Gateway URL '
            'in Settings and open Alembra again.',
          ),
      ],
    };
    return AlertDialog(
      key: const Key('local-model-gateway-mismatch'),
      title: Text(m.gatewayOutOfDate ? 'Local Model Gateway out of date' : 'Alembra out of date'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: body),
        ),
      ),
      actions: [
        TextButton(
          key: const Key('local-model-gateway-mismatch-recheck'),
          onPressed: () {
            Navigator.of(context).pop();
            unawaited(state.runDoctor());
          },
          child: const Text('Re-check'),
        ),
        FilledButton(
          key: const Key('local-model-gateway-mismatch-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

/// Builds the desktop app from source and starts it, from the repository folder.
String _buildCommand(String os) => switch (os) {
  'windows' => r'cd app; flutter build windows --debug; .\build\windows\x64\runner\Debug\alembra.exe',
  'macos' => 'cd app && flutter build macos --debug && open build/macos/Build/Products/Debug/Alembra.app',
  _ => 'cd app && flutter build linux --debug && ./build/linux/x64/debug/bundle/alembra',
};
