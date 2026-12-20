import 'package:alembra/ui/voice_input.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workbench_test.dart' show appStateOf, openView, pumpApp;

Finder get _mic => find.byKey(const Key('voice-input'));
Finder get _countdown => find.byKey(const Key('voice-countdown'));
String _prompt(WidgetTester tester) => tester.widget<TextField>(find.byKey(const Key('composer'))).controller!.text;

void main() {
  testWidgets('the microphone sits inside the right end of the prompt composer', (tester) async {
    await pumpApp(tester);
    final field = tester.getRect(find.byKey(const Key('composer')));
    final mic = tester.getRect(_mic);
    expect(field.contains(mic.center), isTrue);
    expect(mic.center.dx, greaterThan(field.center.dx));
  });

  testWidgets('dictated words go into the prompt, and the user can edit while it listens', (tester) async {
    await pumpApp(tester);
    await tester.tap(_mic);
    await tester.pump(const Duration(milliseconds: 950));
    expect(_countdown, findsOneWidget);
    expect(_prompt(tester), 'Which of these');

    // The user edits while voice input is on: their text stays, and the words
    // still being heard keep arriving.
    await tester.enterText(find.byKey(const Key('composer')), 'Please answer: Which of these');
    await tester.pump(const Duration(milliseconds: 600));
    expect(_prompt(tester), 'Please answer: Which of these approaches would');
    await tester.pump(const Duration(seconds: 3));
    expect(_prompt(tester), 'Please answer: Which of these approaches would be easiest for a small team to maintain?');
    expect(_countdown, findsOneWidget);

    await tester.tap(_mic); // turn it off by hand
    await tester.pump();
    expect(_countdown, findsNothing);
  });

  testWidgets('voice input turns off by itself after 10 seconds', (tester) async {
    await pumpApp(tester);
    await tester.tap(_mic);
    await tester.pump(const Duration(milliseconds: 9900));
    expect(_countdown, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    expect(_countdown, findsNothing);
  });

  testWidgets('the time limit is configurable', (tester) async {
    await pumpApp(tester);
    final state = appStateOf(tester);
    await state.saveConfig(state.config.copy()..voiceInputSeconds = 5);
    await tester.pump();
    await tester.tap(_mic);
    await tester.pump(const Duration(milliseconds: 4900));
    expect(_countdown, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    expect(_countdown, findsNothing);
  });

  testWidgets('Consult turns voice input off and keeps what it heard', (tester) async {
    await pumpApp(tester);
    await tester.tap(_mic);
    await tester.pump(const Duration(milliseconds: 950));
    await tester.tap(find.byKey(const Key('send')));
    await tester.pump();
    expect(_countdown, findsNothing);
    // The sample GPT is unreachable: Consult asks before sending.
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(appStateOf(tester).selectedTurn!.prompt, 'Which of these');
    expect(_prompt(tester), isEmpty);
  });

  testWidgets('Settings change when voice input turns off', (tester) async {
    await pumpApp(tester);
    await openView(tester, 'Settings');
    await tester.scrollUntilVisible(
      find.byKey(const Key('voice-seconds')),
      200,
      scrollable: find.descendant(of: find.byType(Dialog), matching: find.byType(Scrollable)).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('voice-seconds')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('30 seconds').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(appStateOf(tester).config.voiceInputSeconds, 30);
  });

  group('VoiceInput', () {
    testWidgets('words go in at the cursor, with a space before them', (tester) async {
      final text = TextEditingController(text: 'Hello world');
      final voice = VoiceInput(text);
      addTearDown(voice.dispose);
      text.selection = const TextSelection.collapsed(offset: 5);
      voice.start(const Duration(seconds: 10));
      voice.apply('there', false);
      expect(text.text, 'Hello there world');
      voice.apply('there my', false);
      expect(text.text, 'Hello there my world');
      expect(text.selection.baseOffset, 'Hello there my'.length);
      voice.apply('there my friend', true);
      expect(text.text, 'Hello there my friend world');
      voice.stop();
    });

    testWidgets('a phrase the user edits stays theirs; only later words are added', (tester) async {
      final text = TextEditingController();
      final voice = VoiceInput(text);
      addTearDown(voice.dispose);
      voice.start(const Duration(seconds: 10));
      voice.apply('write a poem', false);
      expect(text.text, 'write a poem');
      // The user corrects a word in the phrase still being recognized.
      text.value = const TextEditingValue(text: 'write a haiku', selection: TextSelection.collapsed(offset: 13));
      voice.apply('write a poem about', false);
      expect(text.text, 'write a haiku about');
      voice.apply('write a poem about autumn', true);
      expect(text.text, 'write a haiku about autumn');
      voice.stop();
    });

    testWidgets('typing before the phrase being heard does not duplicate it', (tester) async {
      final text = TextEditingController();
      final voice = VoiceInput(text);
      addTearDown(voice.dispose);
      voice.start(const Duration(seconds: 10));
      voice.apply('compare these', false);
      text.value = const TextEditingValue(text: 'Please compare these', selection: TextSelection.collapsed(offset: 7));
      voice.apply('compare these answers', false);
      expect(text.text, 'Please compare these answers');
      expect(text.selection.baseOffset, 7);
      voice.stop();
    });
  });
}
