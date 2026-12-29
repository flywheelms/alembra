import 'package:flutter/material.dart';

import '../domain/models.dart';
import '../state/app_state.dart';

/// Asks before deleting [turn], number [number] of [consultation], with all
/// its data (D79, D97): from the Dataset view and from Consultation Panel 3.
Future<void> confirmDeleteTurn(
  BuildContext context,
  AppState state,
  Conversation consultation,
  Turn turn,
  int number,
) async {
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Delete turn $number?'),
      content: const Text(
        'Its prompt, responses, Distillation, Refinement and Preference Pairs are deleted on every device, '
        'and the consultation no longer shows it. This cannot be undone.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          key: const Key('delete-turn-confirm'),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (go == true) state.deleteTurn(consultation.id, turn.id);
}
