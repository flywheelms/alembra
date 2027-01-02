/// Help for the rest of the app (Discoverability review, F.5): the composer,
/// a model's governance and parameters, the Account view's sections,
/// Settings, Long-Term Memory, sharing, adding On Device models, Data
/// Steward review, Keyboard Shortcuts and the Dataset view. Each dialog is
/// opened by a ? beside what it explains, and from the command palette.
library;

import 'package:flutter/material.dart';

import '../../keymap/keymap.dart';
import '../widgets/common.dart';

String _key(Keymap k, AppShortcut s) => k.first(s)?.toString() ?? 'no key';

HelpButton _button(String key, String tooltip, Widget dialog) =>
    HelpButton(key: Key(key), tooltip: tooltip, dialog: dialog);

// B5 ─────────────────────────────────────────────────────────────────────────

HelpTopicsDialog composerHelpDialog(Keymap k) => HelpTopicsDialog(
  title: 'How the composer works',
  closeKey: const Key('composer-help-close'),
  topics: [
    (
      'Consult',
      'Type a prompt of at least three characters and press ${_key(k, AppShortcut.sendPrompt)}, or Consult. It goes '
          'to every model selected in the Model Roster bar above, your Active Roster.',
    ),
    (
      'Files and images',
      'The + adds text, PDF and image files for the models to reference in this turn. You can also drop files on '
          'the composer, or paste an image.',
    ),
    (
      'Voice input',
      'The microphone turns your speech into text you can edit as you speak. It turns off after the time set in '
          'Settings, or when you Consult. It is off under Offline Lock, since the browser may send the audio to its '
          'speech service.',
    ),
    (
      'Long-Term Memory',
      'The memory switch will add relevant past answers to your prompt, cited in the responses. It is planned for '
          'Release 27.3.',
    ),
    (
      'Stop',
      'Stop (${_key(k, AppShortcut.stopResponses)}) stops every model working on the prompt just sent and returns '
          'the prompt to the composer, until the Distillation is complete.',
    ),
  ],
);

HelpButton composerHelp(Keymap k) => _button('composer-help', 'How the composer works', composerHelpDialog(k));

// B7 ─────────────────────────────────────────────────────────────────────────

HelpTopicsDialog governanceHelpDialog() => const HelpTopicsDialog(
  title: 'How BYOM Governance works',
  closeKey: Key('governance-help-close'),
  topics: [
    (
      'Bring your own models',
      'You decide, model by model, whether what a model writes may train your Knowledge Clouds. Some providers\' '
          'terms forbid training on their output; some answers you may simply not want to learn from.',
    ),
    (
      'Training-eligible',
      'Its finished responses are paired against your saved Refinement, as the answer your Refinement is preferred '
          'over. A Distillation it writes is the turn\'s training material when you do not refine the turn.',
    ),
    (
      'RAG-only',
      'Nothing it writes trains your Knowledge Clouds: it makes no Preference Pairs, and its Distillations are never '
          'training material. Its responses are kept for Long-Term Memory, to be recalled in later prompts.',
    ),
    ('Defaults', 'OpenRouter Models start RAG-only; every other model starts Training-eligible.'),
    (
      'When a change applies',
      'Each response records the setting its model had when it answered. Changing the setting applies to the '
          'responses the model gives from then on; earlier ones keep theirs.',
    ),
  ],
);

HelpButton governanceHelp() => _button('governance-help', 'How BYOM Governance works', governanceHelpDialog());

// B8 ─────────────────────────────────────────────────────────────────────────

HelpTopicsDialog parametersHelpDialog() => const HelpTopicsDialog(
  title: "How a model's settings work",
  closeKey: Key('parameters-help-close'),
  topics: [
    (
      'Temperature',
      'How much the model varies its wording. Lower is focused and repeatable; higher is more varied, and can '
          'wander.',
    ),
    (
      'Context window',
      'How much text the model reads at once: the prompt, earlier turns, files, and its answer. A larger window '
          "needs more GPU memory for an On Device model. An OpenRouter Model's window is fixed by the model, so it is "
          'shown but cannot be changed.',
    ),
    (
      'Fit the GPU',
      'An On Device model starts with the largest context window that fits your GPU memory. Once you choose '
          'another, Fit the GPU goes back to the largest that fits.',
    ),
    (
      'System prompt',
      'Instructions sent before every prompt to this model, such as a role or a style. Alembra then asks it to '
          'answer in Markdown.',
    ),
    (
      'Loading and unloading',
      'An On Device model answers faster once loaded into GPU memory. Load now loads it at once; Unload now frees '
          'the memory; Keep loaded when idle says how long it stays loaded after an answer.',
    ),
  ],
);

HelpButton parametersHelp() => _button('parameters-help', "How a model's settings work", parametersHelpDialog());

// B10–B12 ────────────────────────────────────────────────────────────────────

HelpTopicsDialog firestoreHelpDialog() => const HelpTopicsDialog(
  title: 'How Firestore works',
  closeKey: Key('firestore-help-close'),
  topics: [
    (
      'What it keeps',
      'Your settings and your Model Library, in Firestore in your own Google Cloud project, so they follow you to '
          'every device. Until it is set up, they stay on this device. Consultations are kept in Google Drive, not '
          'in Firestore.',
    ),
    (
      'Setting it up',
      'Turn Firestore on in a Google Cloud project you own, following the links in this section, then enter the '
          "project's ID, not its name, and Save. Alembra asks you to allow access to it once.",
    ),
    (
      'Personal and work accounts',
      'A Gmail account can set this up itself. With a Google Workspace account, your administrator may block '
          'creating projects or allowing access; Alembra then says what was blocked, so you can ask them.',
    ),
    (
      'Offline',
      'Each device keeps its own copy, so settings work offline and under Offline Lock, and sync when Firestore can '
          'be reached again.',
    ),
  ],
);

HelpButton firestoreHelp() => _button('firestore-help', 'How Firestore works', firestoreHelpDialog());

HelpTopicsDialog driveHelpDialog() => const HelpTopicsDialog(
  title: 'How Google Drive works',
  closeKey: Key('drive-help-close'),
  topics: [
    (
      'Your consultations are yours',
      'Alembra keeps your consultations, Refinements and Preference Pairs in an Alembra folder in your own Google '
          'Drive, one folder per consultation, in readable files you can browse, download and keep. Every device '
          'also keeps a full copy, so Alembra works offline.',
    ),
    (
      'Only its own files',
      'Alembra asks for the narrowest Drive access, which reaches only the files Alembra created. It cannot see '
          'anything else in your Drive.',
    ),
    (
      'Deleting',
      "A consultation deleted with its data goes to Drive's Trash, where you can recover it for 30 days. Skip the "
          'Trash when deleting, under Data protection, deletes it for good at once.',
    ),
  ],
);

HelpButton driveHelp() => _button('drive-help', 'How Google Drive works', driveHelpDialog());

HelpTopicsDialog knowledgeCloudsHelpDialog() => const HelpTopicsDialog(
  title: 'How Knowledge Clouds work',
  closeKey: Key('knowledge-clouds-help-close'),
  topics: [
    (
      'What a Knowledge Cloud is',
      'Where your trained models run, with the Training Pipeline that trains them on your approved Preference Pairs, '
          'and Long-Term Memory. As a model learns from your Refinements, its answers and Distillations start closer '
          'to what you would write.',
    ),
    (
      'Personal',
      'Serves you alone. It will run in your own Google Cloud account, set up by Deploy to Google Cloud, or as an '
          'Alembra-hosted option (Q31). Deploying is planned for Release 27.2.',
    ),
    (
      'Shared',
      'Serves a team or organization, trained on its members\' Refinements. Joining, membership and the guardrails '
          'that keep shared training safe, such as Data Steward review, are still to be decided (Q35).',
    ),
    (
      'On Device',
      'Models that run on your own computer through Ollama, in the Model Library. They work offline and under '
          'Offline Lock.',
    ),
  ],
);

HelpButton knowledgeCloudsHelp({String key = 'knowledge-clouds-help'}) =>
    _button(key, 'How Knowledge Clouds work', knowledgeCloudsHelpDialog());

// B13, B14 ───────────────────────────────────────────────────────────────────

HelpTopicsDialog apiKeysHelpDialog() => const HelpTopicsDialog(
  title: 'How hosted model keys work',
  closeKey: Key('api-keys-help-close'),
  topics: [
    (
      'Each model reached its best way',
      'A frontier model, such as Claude, Gemini, GPT or Mistral, is reached directly with your own key for its '
          'provider when you have one, so your credits and promotions with that provider pay for its answers. Every '
          "other hosted model, open-weight models and Meta's included, and a frontier model without its "
          "provider's key, goes through OpenRouter with one OpenRouter key.",
    ),
    (
      'Connecting OpenRouter',
      'Connect OpenRouter opens OpenRouter in your browser: sign in or sign up, approve Alembra, and OpenRouter '
          'makes a key named Alembra that goes straight to your Local Model Gateway, with nothing to copy or paste. '
          "You can limit or revoke it on OpenRouter's keys page. Pasting a key still works, for example when your "
          'Local Model Gateway runs on another computer.',
    ),
    (
      'Seeing the route',
      "A model's details show how it is reached now: directly with a provider's key, through OpenRouter, or not yet. "
          "Adding or removing a key changes it at once. A model the provider's account doesn't list goes through "
          'OpenRouter, and its details say why.',
    ),
    (
      'Where a key is kept',
      "A key is checked with its provider, then kept only in your Local Model Gateway, in the operating system's "
          'credential store. It is never kept in Firestore or in this app, and never sent back.',
    ),
    (
      'Changing a key',
      'Enter the new key and choose Check and save; a key the provider refuses does not replace one that works. '
          'Revoke an old key with the provider if it may have leaked.',
    ),
  ],
);

HelpButton apiKeysHelp({String key = 'api-keys-help'}) =>
    _button(key, 'How hosted model keys work', apiKeysHelpDialog());

HelpTopicsDialog offlineLockHelpDialog() => const HelpTopicsDialog(
  title: 'How Offline Lock works',
  closeKey: Key('offline-lock-help-close'),
  topics: [
    (
      'What it blocks',
      'Every external network call: OpenRouter Models and hosted Knowledge Clouds, Google Drive and Firestore sync, '
          'Hugging Face downloads and searches, and voice input, since the browser may send audio to its speech '
          'service.',
    ),
    (
      'What still works',
      'On Device models, run by the Local Model Gateway on this computer, and everything kept on this device: your '
          'consultations, settings and Model Library.',
    ),
    ('Turning it off', 'Syncing with Google Drive and Firestore resumes, and anything saved meanwhile is sent.'),
  ],
);

HelpButton offlineLockHelp() => _button('offline-lock-help', 'How Offline Lock works', offlineLockHelpDialog());

// B15 ────────────────────────────────────────────────────────────────────────

HelpTopicsDialog memoryHelpDialog() => const HelpTopicsDialog(
  title: 'How Long-Term Memory works',
  closeKey: Key('memory-help-close'),
  topics: [
    (
      'Planned',
      'Long-Term Memory is planned for Release 27.3. This view shows sample data, so you can see how it will work.',
    ),
    (
      'Memory Sources',
      'A source is history Long-Term Memory can recall: your past consultations, documents, or histories imported '
          'from other assistants. Its switch includes it in retrieval or leaves it out.',
    ),
    (
      'Retrieval',
      'With the memory switch on in the composer, relevant past answers are found and added to your prompt, and '
          'the responses cite what they used. Personal details are scrubbed before indexing.',
    ),
    ('Re-index', 'Reads a source again and rebuilds its part of the index, to pick up what changed.'),
    (
      'Re-Hydration',
      'When a better open-weight base model is released, Re-hydrate trains it on your approved Refinements on cloud '
          'GPUs, so your Knowledge Cloud moves to it without losing what it learned.',
    ),
  ],
);

HelpButton memoryHelp() => _button('memory-help', 'How Long-Term Memory works', memoryHelpDialog());

// B16 ────────────────────────────────────────────────────────────────────────

HelpTopicsDialog sharingHelpDialog() => const HelpTopicsDialog(
  title: 'How sharing consultations works',
  closeKey: Key('sharing-help-close'),
  topics: [
    (
      'Why share',
      'To pass on knowledge you have distilled, so others can learn from it, refine it and train their own models; '
          'to hand off a hard problem or ask for a second opinion; or to keep a copy.',
    ),
    (
      'What the file holds',
      'The turns you choose, with what you include: prompts and attached files always, and, as you pick, responses, '
          'Distillations, Refinements, earlier versions and tags. Download saves it as a file, to send any '
          'way you like.',
    ),
    (
      'Model names',
      'With Blind Mode labels, the default, the file names each model Blind contribution - A, and so on, never the '
          'real one. Show names keeps them.',
    ),
    (
      'Importing',
      'Import opens a shared file, says what it holds and who shared it, and adds it as your own consultation, '
          'marked with who shared it. Names are unique, so it is offered as name-2 when you already have one. You '
          'choose what to include, and whether to keep the model names or make them blind.',
    ),
  ],
);

HelpButton sharingHelp() => _button('sharing-help', 'How sharing consultations works', sharingHelpDialog());

// B17 ────────────────────────────────────────────────────────────────────────

HelpTopicsDialog addOnDeviceHelpDialog() => const HelpTopicsDialog(
  title: 'How adding an On Device model works',
  closeKey: Key('add-on-device-help-close'),
  topics: [
    (
      'Three ways to find one',
      'Recommended lists popular open-weight models that fit this machine. Search Hugging Face finds GGUF models, '
          'the format Ollama runs. The Ollama catalog takes a tag, such as gemma3:12b.',
    ),
    (
      'Quantization',
      'A model comes in several quantizations: smaller files that need less GPU memory, at some cost in quality. '
          'Q4_K_M is a common balance. Pick the largest that fits your GPU.',
    ),
    (
      'Size and GPU memory',
      'A model runs fast when it fits in GPU memory. One too large for the GPU runs partly in system memory, and '
          'its answers are much slower; Alembra warns you before you download it.',
    ),
    (
      'Licenses',
      'Each model shows its license. Some allow only certain uses, or ask you to accept terms on Hugging Face '
          'before downloading.',
    ),
    (
      'Gated models and your token',
      'A gated model needs a Hugging Face token, set in the Local Device Doctor. The token is kept only by the Local '
          'Model Gateway, never by Alembra or alembra.org.',
    ),
  ],
);

HelpButton addOnDeviceHelp() =>
    _button('add-on-device-help', 'How adding an On Device model works', addOnDeviceHelpDialog());

// B18 ────────────────────────────────────────────────────────────────────────

HelpTopicsDialog stewardshipHelpDialog() => const HelpTopicsDialog(
  title: 'How Data Steward review works',
  closeKey: Key('stewardship-help-close'),
  topics: [
    (
      'Proposed',
      'Data Steward review is a proposed guardrail for Shared Knowledge Clouds, planned for Release 27.4; its '
          'details are still open (Q35). This view shows sample data.',
    ),
    (
      'Why review',
      "A Shared Knowledge Cloud trains on its members' Refinements. Review keeps a careless or malicious Refinement "
          'from teaching the shared model something wrong.',
    ),
    (
      'What you see',
      'Who submitted it and their role, and the prompt and Refinement after personal details were redacted '
          'automatically, with what was redacted.',
    ),
    (
      'Approve or Reject',
      'Approve for shared training lets the Shared Knowledge Cloud train on it. Reject keeps it out.',
    ),
  ],
);

HelpButton stewardshipHelp() => _button('stewardship-help', 'How Data Steward review works', stewardshipHelpDialog());

// B19 ────────────────────────────────────────────────────────────────────────

HelpTopicsDialog shortcutsHelpDialog(Keymap k) => HelpTopicsDialog(
  title: 'How keyboard shortcuts work',
  closeKey: const Key('shortcuts-help-close'),
  topics: [
    (
      'VS Code keys',
      'Alembra uses the keys VS Code uses for the same actions, so they are already in your fingers. A key that '
          'means something in VS Code never means something else here.',
    ),
    (
      'Changing a key',
      "A row's menu changes, adds, removes or resets its keybinding. Press the keys you want, then Enter. For a "
          'chord, press two keys in a row, such as Ctrl+K then Ctrl+S. Start with Ctrl, Alt or Super, or use a '
          'function key, so the shortcut does not take over typing. Your changes follow you to every device.',
    ),
    (
      'In a browser',
      'A browser keeps some keys for itself, such as Ctrl+N for a new window. Alembra marks those keys, and adds '
          'another where it can: Ctrl+Alt+N also starts a consultation. The command palette '
          '(${_key(k, AppShortcut.commandPalette)}) runs every command, whatever the browser takes.',
    ),
    (
      'Import and export',
      'Import applies the keys from your VS Code keybindings.json for the commands Alembra also has. Export copies '
          'your changes in the same format.',
    ),
  ],
);

HelpButton shortcutsHelp(Keymap k) => _button('shortcuts-help', 'How keyboard shortcuts work', shortcutsHelpDialog(k));

// B20 ────────────────────────────────────────────────────────────────────────

HelpTopicsDialog datasetHelpDialog() => const HelpTopicsDialog(
  title: 'How the Dataset works',
  closeKey: Key('dataset-help-close'),
  topics: [
    (
      'Your training data',
      'One dataset per consultation, with its turns: each prompt, the responses, the Distillation, your '
          'Refinement and the Preference Pairs made from them. A consultation deleted from the Consultations view '
          'with its data kept is still listed here, until you delete it here.',
    ),
    (
      'Approve, Exclude, Approve all',
      'Only approved pairs train your Knowledge Clouds. Approve one pair, Exclude it to leave it out, or Approve all '
          "of a turn's pairs at once. The Preference Pairs ? explains each pair.",
    ),
    (
      'Tags',
      'Tags find a consultation in search, and choose which Training Pipelines train on it. Add one with Enter; '
          'tags other consultations use are offered.',
    ),
    (
      'Search',
      'The Search drop-down picks what the field matches: description, tags, who shared it, prompts, or all of '
          'these.',
    ),
    (
      'Export JSONL',
      'Saves the listed consultations, or the selected one, as a JSONL file, one consultation per line: to keep, '
          'share or train elsewhere.',
    ),
    (
      'From here to training',
      'A Training Pipeline trains its model on the approved pairs it has not trained on yet, from the consultations '
          'its tags select.',
    ),
  ],
);

HelpButton datasetHelp() => _button('dataset-help', 'How the Dataset works', datasetHelpDialog());
