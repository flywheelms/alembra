import 'package:flutter/material.dart';

import '../../domain/models.dart';

/// Whether a model's responses may be used as training data: its BYOM
/// Governance as one switch, on for Training-eligible and off for RAG-only.
/// The same toggle is in the Add a Frontier Model dialog and in every
/// model's details.
class TrainingDataToggle extends StatelessWidget {
  const TrainingDataToggle({super.key, required this.governance, required this.onChanged, this.hosted = false});

  final Governance governance;
  final ValueChanged<Governance> onChanged;

  /// A hosted model, whose provider's terms may forbid training on its
  /// answers (Q5).
  final bool hosted;

  @override
  Widget build(BuildContext context) {
    final on = governance == Governance.trainingEligible;
    return SwitchListTile(
      key: const Key('training-data-toggle'),
      contentPadding: EdgeInsets.zero,
      title: const Text('Use its responses as training data'),
      subtitle: Text(
        [
          on
              ? 'Training-eligible: its responses may be used in Preference Pairs, as the answer your Refinement is '
                    "preferred over, and a Distillation it writes may train your Knowledge Clouds when you don't refine "
                    'the turn.'
              : 'RAG-only: nothing from this model trains your Knowledge Clouds: no Preference Pairs from its '
                    'responses, and its Distillations are never training material. Its responses are kept for '
                    'Long-Term Memory.',
          if (hosted) "Check the provider's terms first: many forbid training other models on their answers.",
        ].join(' '),
      ),
      value: on,
      onChanged: (v) => onChanged(v ? Governance.trainingEligible : Governance.ragOnly),
    );
  }
}
