/// The help dialogs for the core workflow (Discoverability review, F.3):
/// the Consultation panel, Blind Mode, the Refinement and Distillation tabs,
/// the Model Library and the Distillation Configuration. Each is a
/// [HelpTopicsDialog] opened by a ? ([HelpButton]); shortcuts are read from
/// the user's keymap, so a rebound key reads right.
library;

import 'package:flutter/material.dart';

import '../../keymap/keymap.dart';
import '../widgets/common.dart';

String _key(Keymap k, AppShortcut s) => k.first(s)?.toString() ?? 'no key';

/// How a consultation works, from the Consultation panel's header.
HelpButton consultationHelp(Keymap k) => HelpButton(
  key: const Key('consultation-help'),
  tooltip: 'How a consultation works',
  dialog: HelpTopicsDialog(
    title: 'How a consultation works',
    closeKey: const Key('consultation-help-close'),
    topics: [
      (
        'A turn',
        'Type a prompt in the composer and press ${_key(k, AppShortcut.sendPrompt)}. Every model selected in the '
            'Model Roster bar, your Active Roster, answers it. One prompt and its answers make a turn; a consultation '
            'is a series of turns, each carrying its Refinement, or else its Distillation, into the next. '
            '${_key(k, AppShortcut.stopResponses)} stops the models working on the prompt just sent.',
      ),
      (
        'Models, Distillation and Refinement',
        'Three tabs run down the right edge (${_key(k, AppShortcut.nextTab)} moves between them). Models holds each '
            "model's response. Distillation holds the Distillation Model's analysis of the responses, ending in a "
            'Distilled Response. Refinement is where you write your own answer. The tab icons show how far the turn '
            'has got: white before a step starts, amber while it works, green once it is complete, red if it failed.',
      ),
      (
        'Tabbed and Split-Grid View',
        'The switch in the header shows the responses one at a time, in tabs, or side by side '
            '(${_key(k, AppShortcut.toggleLayout)}). ${_key(k, AppShortcut.responseAtIndex)} shows the response in '
            'that tab position.',
      ),
      (
        'Blind Mode',
        'The eye in the header hides model names, so each response is judged on its merits. It applies to this '
            'consultation only; Settings sets the default for new ones.',
      ),
      (
        'Distillation Model and Configuration',
        'The line above the Model Roster picks the model that distills the next turn, and the configuration '
            "version it follows. A turn's Distillation tab shows what distilled that turn, and can change it for "
            'that turn alone.',
      ),
      (
        'Delete a turn',
        'The trash in the header deletes the selected turn after asking: its prompt, responses, Distillation, '
            'Refinement and Preference Pairs are erased on every device and from Google Drive.',
      ),
      (
        'Where it goes next',
        'A saved Refinement, or else a Distillation written by a training-eligible model, is the turn\'s training '
            'material. The Dataset view shows the Preference Pairs made from it, to approve before training.',
      ),
    ],
  ),
);

/// Blind Mode: what it hides and where it is set.
HelpButton blindModeHelp() => const HelpButton(
  key: Key('blind-mode-help'),
  tooltip: 'How Blind Mode works',
  dialog: HelpTopicsDialog(
    title: 'How Blind Mode works',
    closeKey: Key('blind-mode-help-close'),
    topics: [
      (
        'Why hide names',
        "A model's name colors how its answer is read. With names hidden, you compare the answers on their merits, "
            'and your Refinement reflects what was said, not who said it.',
      ),
      (
        'What you see',
        'Each response is labeled with a letter, A, B, C, in place of its model\'s name. Turning Blind Mode off shows '
            'the names again; turning it back on hides them.',
      ),
      (
        'This consultation, or every new one',
        'The eye in the Consultation header, and Blind Mode for this consultation in the status bar, change the '
            'consultation you are in; each consultation keeps its own, so revealing one reveals no other. '
            'Start new consultations in Blind Mode, in Settings or the status bar, sets what a new one starts with.',
      ),
      (
        'The Distillation Model',
        'The Distillation Model never sees model names, whether Blind Mode is on or off: it always reads the '
            'responses under letters. Blind Mode changes only what you see.',
      ),
      (
        'Sharing',
        'Sharing a consultation with Blind Mode labels names each model Blind contribution - A, and so on, never '
            'the real one.',
      ),
    ],
  ),
);

/// The Refinement tab: writing, copying in, saving.
HelpButton refinementHelp() => const HelpButton(
  key: Key('refinement-help'),
  tooltip: 'How the Refinement works',
  dialog: HelpTopicsDialog(
    title: 'How the Refinement works',
    closeKey: Key('refinement-help-close'),
    topics: [
      (
        'What it is',
        "Your own answer to the turn's prompt: read the responses and the Distillation, then refine it with your own "
            'knowledge and judgment. A saved Refinement is what your Knowledge Clouds learn from.',
      ),
      (
        'Write, Split and Preview',
        'It is a Markdown editor. Write shows the source, styled as you type; Split shows it beside its preview; '
            'Preview shows only the result. The mode you pick is kept for the session.',
      ),
      (
        'The toolbar',
        'Bold, Italic, Heading, lists, Quote, code and Link each apply to the selection as one edit. Ctrl+Z takes '
            'back an edit and Ctrl+Shift+Z or Ctrl+Y puts it back, even after you leave the tab and return.',
      ),
      (
        'Copying in',
        "Copy the current Distillation inserts this turn's Distilled Response at the cursor, once it is complete. "
            "Once an earlier turn has one, Copy Refinement and its drop-down copy in that turn's saved Refinement, or "
            'its Distillation when it has none. Responses are not copied in; you write the rest.',
      ),
      (
        'Drafts',
        'An unsaved draft is kept for each turn while Alembra runs, so you can leave the tab to read a response and '
            'come back to it. Unsaved drafts are listed before you quit.',
      ),
      (
        'Save and Discard',
        'Save Refinement makes it the turn\'s training material, in place of the Distillation. It is paired against '
            'each finished response from a training-eligible model, and the Dataset view lists those Preference '
            'Pairs. Discard removes the saved Refinement and its Preference Pairs. A Refinement identical to a '
            'response or to the Distillation is not training material.',
      ),
    ],
  ),
);

/// The Distillation tab: the Turn Distillation and what it is for.
HelpButton distillationTabHelp() => const HelpButton(
  key: Key('distillation-tab-help'),
  tooltip: 'How the Distillation works',
  dialog: HelpTopicsDialog(
    title: 'How the Distillation works',
    closeKey: Key('distillation-tab-help-close'),
    topics: [
      (
        'What the Distillation Model writes',
        'Once the responses have arrived, the Distillation Model compares them: it audits each one, maps where they '
            'agree and disagree, and distills the best of each. That whole analysis is the Turn Distillation. It never '
            'names a best answer.',
      ),
      (
        'The Distilled Response',
        'The Turn Distillation ends with a standalone answer to the prompt, the Distilled Response. The tab shows it '
            'first; the analysis behind it folds away below.',
      ),
      (
        'Which model and configuration',
        'The drop-downs at the top pick the Distillation Model for this turn, from every healthy model whose '
            'context window can hold a Distillation, and the configuration version it follows. Picking another '
            'distills the turn again. The Distillation glyph opens that version in the Distillation Configuration.',
      ),
      (
        'Self-Judge',
        'When the Distillation Model also answered the turn, a Self-Judge badge says it is judging its own response '
            'among the others. It still reads every response under a letter, never a name.',
      ),
      (
        'Distill now',
        'If the Distillation did not finish, because it failed, timed out or was interrupted by a reload, Distill '
            'now runs it again on the responses that arrived.',
      ),
      (
        'What it is for',
        'It is a starting point for your Refinement, which may use it or not. Without a saved Refinement, the '
            "Distilled Response is the turn's training material, unless a RAG-only model, such as a Frontier Model, "
            'wrote it.',
      ),
    ],
  ),
);

/// The Model Library: categories, the Roster, and each model's details.
HelpButton modelLibraryHelp() => const HelpButton(
  key: Key('model-library-help'),
  tooltip: 'How the Model Library works',
  dialog: HelpTopicsDialog(
    title: 'How the Model Library works',
    closeKey: Key('model-library-help-close'),
    topics: [
      (
        'Every model you can consult',
        'The Model Library lists every model you have added, grouped by category: Frontier Models, reached through '
            'their providers\' APIs; On Device Knowledge Cloud models, run on this computer by Ollama; and your '
            'Personal and Shared Knowledge Clouds, the models you train.',
      ),
      (
        'Model Library, Model Roster, Active Roster',
        'Check a model in the Roster column to put it in the Model Roster bar above the composer. Select a chip in '
            'that bar to put the model in the Active Roster, which answers the next prompt. So the Roster column '
            'decides which models are at hand, and the bar decides which of them are consulted.',
      ),
      (
        'Adding models',
        "Each category's Manage button opens its page: add a Frontier Model by its provider's model ID, download an "
            'On Device model from Hugging Face or the Ollama catalog, or connect a Knowledge Cloud.',
      ),
      (
        "A model's details",
        'Select a model to see its connection, test it, and change its settings: temperature, context window and '
            'system prompt. An On Device model can be loaded into GPU memory now, unloaded, or kept loaded when '
            'idle.',
      ),
      (
        'BYOM Governance',
        'Training-eligible models\' responses may be used in Preference Pairs, and their Distillations may train '
            'your Knowledge Clouds. Nothing from a RAG-only model trains them; its responses are kept for Long-Term '
            'Memory. Frontier Models start RAG-only; every other model starts training-eligible.',
      ),
      (
        'The Local Device Doctor',
        'When On Device models will not run, the Doctor checks this computer, the Local Model Gateway, Ollama and '
            'the GPU, and says how to fix what it finds.',
      ),
    ],
  ),
);

/// The Distillation Configuration: versions, sections, saving.
HelpButton distillationConfigurationHelp(Keymap k) => HelpButton(
  key: const Key('distillation-configuration-help'),
  tooltip: 'How the Distillation Configuration works',
  dialog: HelpTopicsDialog(
    title: 'How the Distillation Configuration works',
    closeKey: const Key('distillation-configuration-help-close'),
    topics: [
      (
        'What it is',
        'Any model can be the Distillation Model. The Distillation Configuration is what makes it one: the '
            'instructions and settings it follows to compare a turn\'s responses and write the Distilled Response.',
      ),
      (
        'Standard and Custom versions',
        'Standard versions come with Alembra and are read-only. Edit any section of one and save, and your edits '
            'become a new Custom version, which you can rename. Every version is kept.',
      ),
      (
        'Default for new turns',
        'The drop-down at the top picks the version new turns use. A turn records the version that distilled it, '
            'and its Distillation tab can pick another for that turn alone.',
      ),
      (
        'The sections',
        'C1 to C9 are grouped as Profile & Scope, Prompt Specification and Runtime & Safeguards. Each row says '
            'whether it is the default, customized or changed; a dot marks unsaved changes and a triangle a problem. '
            'Select one to edit it; its editor has Reset section to default.',
      ),
      (
        'Saving',
        'Edits to any number of sections form one draft, kept on this device. Save as Custom N '
            '(${_key(k, AppShortcut.saveDistillation)}) saves them all as one new version; Discard changes drops '
            'them after asking.',
      ),
      (
        'Compare, Import and Export',
        'The Compare drop-down picks another version: each section row then says whether it is the same or changed '
            'since that version, and its editor shows what changed. Export saves a Custom version as a file to share; '
            'Import adds a shared file as a new Custom version.',
      ),
      (
        'Assembled prompt',
        'Shows the whole prompt the Distillation Model receives for the selected turn, or a sample turn, with every '
            'section in place.',
      ),
    ],
  ),
);
