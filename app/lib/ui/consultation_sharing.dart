/// Share and Import for consultations (EP-016, "Pass the Ball"; D66). Both
/// are planned: for now each opens a dialog that says so and explains the use
/// cases. Open details are tracked in Q46.
library;

import 'package:flutter/material.dart';

import 'widgets/common.dart';
import 'widgets/consultation_import_icon.dart';

/// Explains Share, from a consultation's row in the Consultation view's Panel 2.
Future<void> showShareConsultation(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) => const PlannedFeatureDialog(
    key: Key('share-dialog'),
    title: 'Share a consultation',
    icon: Icon(Icons.share_outlined),
    intro:
        'Pass the ball: send this consultation to another Alembra user, so they can continue it with their own '
        'models and their own knowledge and judgment, and pass it back to you.',
    sections: [
      PlannedSection('When you would use it', [
        '**Share knowledge you have distilled.** When a consultation produces new knowledge, in its Distillations and '
            'your Refinements, send it to your associates. They can learn from it, refine it '
            'further with their own knowledge and judgment, and use it to train their own models.',
        '**Pass the ball on a hard problem.** You consult your Active Roster and refine the Distillation, then share '
            'the consultation. Your colleague imports it, asks the next question of their own Active Roster, refines '
            'that turn and shares it back. You go back and forth until you have the answer.',
        '**Ask for a second opinion.** Send your consultation to someone who knows the subject better, so they can '
            'review the answers, the Distillation and your Refinement, and add what only they know.',
        '**Hand off work.** Whoever picks up a task gets the whole consultation: every question, every answer and '
            'every Refinement, with who wrote what.',
        '**Keep a copy.** Save the consultation as a file, as a backup or to open it in another account.',
      ]),
      PlannedSection('How it will work', [
        'Choose **Share** beside the consultation in the Consultations list.',
        'Choose what to include: the models\' responses, the Distillation, your Refinements, and whether model names '
            'stay hidden behind Blind Mode labels.',
        'Send it by **email** or **text message**, or **save it as a file** (`.alembra`) to send any way you like. '
            'On the desktop, Alembra uses the save dialog and your system\'s share options; in the browser, a download '
            'or the browser\'s own sharing.',
      ]),
      PlannedSection('What travels with it', [
        'One standard, versioned file format that any Alembra can read: every turn, each response with its model, '
            'the Distillation, every Refinement version and the Contribution Record.',
        'Who shared it and when, and who wrote each turn and Refinement, so the back-and-forth stays clear.',
        'Its tags.',
      ]),
      PlannedSection('What the recipient can do', [
        'Once imported, the consultation is the recipient\'s, like one of their own, marked as imported from you. '
            'They can add turns, add and remove tags, and train their own models on it, your Refinements and Distillations '
            'included.',
        'A consultation can hold sensitive prompts and answers. Share it only with people you trust.',
      ]),
    ],
  ),
);

/// Explains Import, from the Consultation view's Panel 2 header.
Future<void> showImportConsultation(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) => const PlannedFeatureDialog(
    key: Key('import-dialog'),
    title: 'Import a consultation',
    icon: ConsultationImportIcon(),
    intro:
        'Open a consultation that another Alembra user shared with you, or one you saved, and continue it as your '
        'own.',
    sections: [
      PlannedSection('When you would use it', [
        '**Your turn with the ball.** A colleague passed you a consultation on a hard problem. Import it, ask the '
            'next question of your own Active Roster, refine that turn, and share it back.',
        '**Give a second opinion.** Someone asked for your view: import their consultation, review the answers, the '
            'Distillation and their Refinement, and add what only you know.',
        '**Pick up a consultation that came back.** When a consultation you shared returns with new turns, importing '
            'it adds those turns to the one you already have, instead of making a copy.',
        '**Restore a saved copy**, or bring a consultation over from another account.',
      ]),
      PlannedSection('How it will work', [
        'Choose **Import** here and pick a `.alembra` file, or drag the file onto the Consultations list.',
        'Alembra checks the file and shows what is in it before anything changes: who shared it and when, its '
            'turns, and the models that answered.',
        'It then appears in your Consultations as a new consultation, marked as imported and from whom, or, when it '
            'continues one you already have, its new turns are added to that one.',
      ]),
      PlannedSection('Continuing the consultation', [
        'Your next prompt goes to your own Active Roster. As in any consultation, each earlier turn carries its '
            'Refinement forward, or its Distillation if it has none.',
        'Models you do not have are shown by name, with their answers, for you to read and compare.',
      ]),
      PlannedSection('It is yours now', [
        'An imported consultation is treated like one of your own. It keeps a note of who shared it with you.',
        'Add and remove its tags, as in any consultation.',
        'Use it to train your models, as you would your own: each turn\'s Refinement, or its Distillation where it has none.',
        'A Frontier Model\'s answers and Distillations are always reference-only (RAG), in any consultation.',
      ]),
    ],
  ),
);

/// A titled list of points in a [PlannedFeatureDialog]. `**bold**` spans in a
/// point are shown in bold, and `` `code` `` spans in a monospace font.
class PlannedSection {
  const PlannedSection(this.heading, this.points);

  final String heading;
  final List<String> points;
}

/// A dialog for a feature that is planned but not yet built: it says so, and
/// explains what the feature is for.
class PlannedFeatureDialog extends StatelessWidget {
  const PlannedFeatureDialog({
    super.key,
    required this.title,
    required this.icon,
    required this.intro,
    required this.sections,
    this.epic = 'EP-016',
    this.question = 'Q46',
  });

  final String title;

  /// Shown beside the introduction, at 28 px in the primary color.
  final Widget icon;
  final String intro;
  final List<PlannedSection> sections;

  /// The roadmap epic that will build it.
  final String epic;

  /// The open question that holds its undecided details.
  final String question;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 800),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PanelHeader(
              title: title,
              actions: [
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      key: const Key('not-yet-implemented'),
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: scheme.tertiaryContainer.withValues(alpha: 0.35),
                        border: Border.all(color: scheme.tertiary),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.construction_outlined, color: scheme.tertiary),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Not yet implemented. This is planned for a coming release ($epic on the roadmap); '
                              'here is what it will do.',
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                          const SizedBox(width: 8),
                          OpenQuestionBadge(question, tooltip: 'Details still to decide: $question'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        IconTheme.merge(
                          data: IconThemeData(size: 28, color: scheme.primary),
                          child: icon,
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: Text(intro, style: theme.textTheme.bodyLarge)),
                      ],
                    ),
                    for (final s in sections) ...[
                      const SizedBox(height: 18),
                      Text(s.heading, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 6),
                      for (final p in s.points)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(padding: EdgeInsets.only(top: 1), child: Text('•  ')),
                              Expanded(child: Text.rich(_rich(p, theme))),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  key: const Key('planned-close'),
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Splits [text] into plain, `**bold**` and `` `code` `` spans.
  static TextSpan _rich(String text, ThemeData theme) {
    final spans = <InlineSpan>[];
    final pattern = RegExp(r'\*\*(.+?)\*\*|`(.+?)`');
    var at = 0;
    for (final m in pattern.allMatches(text)) {
      if (m.start > at) spans.add(TextSpan(text: text.substring(at, m.start)));
      spans.add(
        m.group(1) != null
            ? TextSpan(
                text: m.group(1),
                style: const TextStyle(fontWeight: FontWeight.w600),
              )
            : TextSpan(
                text: m.group(2),
                style: const TextStyle(fontFamily: 'monospace'),
              ),
      );
      at = m.end;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    return TextSpan(style: theme.textTheme.bodyMedium, children: spans);
  }
}
