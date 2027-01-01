import 'dart:io';

import 'package:alembra/ui/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The end of the call that starts at [open], the index of its "(".
int _closing(String src, int open) {
  var depth = 0;
  for (var i = open; i < src.length; i++) {
    if (src[i] == '(') depth++;
    if (src[i] == ')' && --depth == 0) return i;
  }
  return src.length;
}

void main() {
  // docs/UX_Layout.md, "Discoverable, Frictionless, Self-Documenting": an
  // icon-only button says what it does on hover. Every IconButton under
  // lib/ui needs a tooltip of its own or a Tooltip just around it.
  test('every IconButton in the UI has a tooltip', () {
    final missing = <String>[];
    final files = Directory(
      'lib/ui',
    ).listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));
    for (final file in files) {
      final src = file.readAsStringSync();
      for (final m in RegExp(r'\bIconButton(\.\w+)?\(').allMatches(src)) {
        final open = m.end - 1;
        final call = src.substring(m.start, _closing(src, open) + 1);
        final before = src.substring((m.start - 200).clamp(0, m.start), m.start);
        // A Tooltip wrapping the button sits just before it: "Tooltip(...child: IconButton(".
        final wrapped = RegExp(r'Tooltip\([\s\S]*child:\s*$').hasMatch(before);
        if (!call.contains('tooltip:') && !wrapped) {
          missing.add('${file.path}:${'\n'.allMatches(src.substring(0, m.start)).length + 1}');
        }
      }
    }
    expect(missing, isEmpty, reason: 'IconButtons without a tooltip');
  });

  Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

  testWidgets('a PanelHeader shows its ? last, and the ? opens the help dialog', (tester) async {
    await tester.pumpWidget(
      host(
        PanelHeader(
          title: 'Example',
          actions: [
            IconButton(
              key: const Key('an-action'),
              tooltip: 'An action',
              icon: const Icon(Icons.add),
              onPressed: () {},
            ),
          ],
          help: const HelpButton(
            key: Key('example-help'),
            tooltip: 'About this panel',
            dialog: HelpTopicsDialog(
              title: 'Example',
              topics: [('What it is', 'An explanation.')],
              closeKey: Key('example-help-close'),
            ),
          ),
        ),
      ),
    );
    final action = tester.getCenter(find.byKey(const Key('an-action')));
    final help = tester.getCenter(find.byKey(const Key('example-help')));
    expect(help.dx, greaterThan(action.dx), reason: 'the ? is the last thing in the header');

    await tester.tap(find.byKey(const Key('example-help')));
    await tester.pumpAndSettle();
    expect(find.text('An explanation.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('example-help-close')));
    await tester.pumpAndSettle();
    expect(find.text('An explanation.'), findsNothing);
  });

  testWidgets('a PanelHeader subtitle can be read whole in its tooltip', (tester) async {
    const text = 'A subtitle long enough to be cut off in a narrow panel';
    await tester.pumpWidget(
      host(
        const SizedBox(
          width: 200,
          child: PanelHeader(title: 'Example', subtitle: text),
        ),
      ),
    );
    final tooltip = tester.widget<Tooltip>(
      find.ancestor(of: find.byKey(const Key('panel-header-subtitle')), matching: find.byType(Tooltip)).first,
    );
    expect(tooltip.message, text);
  });

  testWidgets('a short title leaves no gap before its subtitle', (tester) async {
    const text = 'A subtitle long enough to be cut off in a narrow panel';
    await tester.pumpWidget(
      host(
        const SizedBox(
          width: 320,
          child: PanelHeader(title: 'Short', subtitle: text),
        ),
      ),
    );
    final title = tester.getRect(find.text('SHORT'));
    final subtitle = tester.getRect(find.byKey(const Key('panel-header-subtitle')));
    expect(subtitle.left - title.right, lessThanOrEqualTo(8.5), reason: 'the subtitle starts right after the title');
    expect(subtitle.right, greaterThan(300), reason: 'the subtitle uses the rest of the header');
  });
}
