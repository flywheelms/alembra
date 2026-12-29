/// Connection-health dialogs (docs/UX_Layout.md, Connection health).
library;

import 'package:flutter/material.dart';

import '../domain/models.dart';
import '../state/app_state.dart';

/// "ABC", "ABC and XYZ", or "ABC, XYZ, and DEF".
/// [names] as a list in words: `A`, `A and B`, `A, B, and C`.
String listOfNames(List<String> names) => switch (names.length) {
  1 => names.single,
  2 => '${names[0]} and ${names[1]}',
  _ => '${names.sublist(0, names.length - 1).join(', ')}, and ${names.last}',
};

/// Asked when Consult finds some of the Active Roster unreachable.
String unreachableConsultMessage(List<String> names) => names.length == 1
    ? 'The ${names.single} model is unreachable. Remove from the Active Roster and continue?'
    : 'The ${listOfNames(names)} models are unreachable. Remove from the Active Roster and continue?';

/// Shown when Consult finds the whole Active Roster unreachable.
const noModelsReachableMessage = 'No models are reachable. Consultation is not available.';

/// Shown when an unreachable model is checked in the Model Inventory.
String unreachableBarMessage(String name, {bool offline = false}) =>
    'The $name model is ${offline ? 'offline' : 'unreachable'} and cannot be added to the Model Roster at this time.';

/// Shown when an unreachable model is selected in the Model Roster.
String unreachableActivateMessage(String name) =>
    'The $name model is unreachable and cannot be added to the Active Roster at this time.';

/// Tooltip of an offline model's roster entry and checkbox.
String offlineTooltip(String name) =>
    '$name is offline, so it cannot be added to the Model Roster. Start it, then use Test connection.';

/// Tooltip of an unreachable model's chip and roster entry.
String unreachableTooltip(String name) =>
    '$name is unreachable. Check the provider key on the Gateway, then use Test connection in the Model Inventory.';

/// Checks or unchecks [m] in the Model Inventory. Checking puts it in the
/// Model Roster after a connection check; an unreachable or offline model
/// is not added, and a dialog says why. Unchecking also deselects it.
Future<void> toggleBarChecked(BuildContext context, RosterModel m) async {
  final state = AppScope.of(context);
  if (m.inRosterBar) {
    state.removeFromBar(m.id);
    return;
  }
  if (await state.addToBarIfReachable(m.id) || !context.mounted) return;
  await _inform(
    context,
    m.health == HealthStatus.offline ? 'Model offline' : 'Model unreachable',
    unreachableBarMessage(m.name, offline: m.health == HealthStatus.offline),
  );
}

/// Selects or deselects [m] in the Model Roster (the Active Roster).
/// Selecting checks its connection first; an unreachable model is not
/// selected, and a dialog says why.
Future<void> toggleActiveChecked(BuildContext context, RosterModel m) async {
  final state = AppScope.of(context);
  if (m.active) {
    state.toggleActive(m.id);
    return;
  }
  if (await state.activateIfReachable(m.id) || !context.mounted) return;
  await _inform(context, 'Model unreachable', unreachableActivateMessage(m.name));
}

/// Checks the connection of every model the prompt goes to. Returns true to
/// send. If some are unreachable, asks to remove them from the Active Roster
/// and continue; if all are, says consultation is not available.
Future<bool> confirmConsult(BuildContext context) async {
  final state = AppScope.of(context);
  final total = state.consultRoster.length;
  final unreachable = await state.checkConsultRoster();
  if (unreachable.isEmpty) return true;
  if (!context.mounted) return false;
  if (unreachable.length == total) {
    await _inform(context, 'Consultation not available', noModelsReachableMessage);
    return false;
  }
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      key: const Key('unreachable-dialog'),
      icon: const Icon(Icons.square),
      iconColor: Theme.of(ctx).colorScheme.onSurface,
      title: const Text('Unreachable models'),
      content: Text(unreachableConsultMessage([for (final m in unreachable) m.name])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Continue')),
      ],
    ),
  );
  if (go != true) return false;
  state.deactivate(unreachable);
  return true;
}

Future<void> _inform(BuildContext context, String title, String message) => showDialog<void>(
  context: context,
  builder: (ctx) => AlertDialog(
    key: const Key('unreachable-dialog'),
    icon: const Icon(Icons.square),
    iconColor: Theme.of(ctx).colorScheme.onSurface,
    title: Text(title),
    content: Text(message),
    actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
  ),
);
