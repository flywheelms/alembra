import 'package:alembra/ui/widgets/markdown_clipboard.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const answer = '''Okay, let's break down the character of Madrid.

**Madrid: Energetic, Passionate, and Relaxed**

*   **Overall Vibe:** Madrid exudes a vibrant, energetic charm.
*   **Pace of Life:** Generally more relaxed than Paris. The *siesta* tradition still influences the day.
*   **Atmosphere:** Passionate, lively, and often loud.

1. First step
2. Second step

See [the guide](https://example.com/guide "Guide") for more.''';

  group('markdownOfSelection', () {
    test('whole list items keep their markers and emphasis', () {
      // The rendered text SelectionArea copies: bullets as •, no markup.
      const selected =
          '•\nPace of Life: Generally more relaxed than Paris. The siesta tradition still influences the day.\n'
          '•\nAtmosphere: Passionate, lively, and often loud.';
      expect(
        markdownOfSelection(answer, selected),
        '*   **Pace of Life:** Generally more relaxed than Paris. The *siesta* tradition still influences the day.\n'
        '*   **Atmosphere:** Passionate, lively, and often loud.',
      );
    });

    test('a heading keeps its emphasis', () {
      expect(
        markdownOfSelection(answer, 'Madrid: Energetic, Passionate, and Relaxed'),
        '**Madrid: Energetic, Passionate, and Relaxed**',
      );
    });

    test('numbered items keep their numbers', () {
      expect(markdownOfSelection(answer, 'First step\nSecond step'), '1. First step\n2. Second step');
    });

    test('part of a line keeps the emphasis around its words', () {
      expect(markdownOfSelection(answer, 'The siesta tradition'), 'The *siesta* tradition');
    });

    test('a link keeps its destination', () {
      expect(
        markdownOfSelection(answer, 'See the guide for more.'),
        'See [the guide](https://example.com/guide "Guide") for more.',
      );
    });

    test('a selection starting or ending inside a word', () {
      expect(markdownOfSelection(answer, 'ace of Life: Generally mo'), 'ace of Life:** Generally mo');
    });

    test('text not in the source is copied as it is', () {
      expect(markdownOfSelection(answer, 'Something else entirely'), 'Something else entirely');
      expect(markdownOfSelection(answer, '•'), '•');
    });
  });

  group('adaptPastedMarkdown', () {
    test('lines pasted just after a bullet item continue the list with its bullet', () {
      const pasted = 'Pace of Life: Generally more relaxed.\n\n• Atmosphere: Passionate.\n• Style: Practical.';
      expect(
        adaptPastedMarkdown(pasted, before: '# Heading\n* my bullet\n'),
        '* Pace of Life: Generally more relaxed.\n* Atmosphere: Passionate.\n* Style: Practical.',
      );
    });

    test('Markdown items take the list bullet in place of their own', () {
      expect(
        adaptPastedMarkdown('*   **Overall Vibe:** Vibrant.\n*   **Pace:** Relaxed.', before: '- first\n'),
        '- **Overall Vibe:** Vibrant.\n- **Pace:** Relaxed.',
      );
    });

    test('a numbered list is numbered on', () {
      expect(adaptPastedMarkdown('Third\nFourth', before: '1. One\n2. Two\n'), '3. Third\n4. Fourth');
    });

    test('after a bare marker the first line joins it and the rest follow', () {
      expect(adaptPastedMarkdown('Third\nFourth', before: '1. One\n2. Two\n3. '), 'Third\n4. Fourth');
      expect(adaptPastedMarkdown('A\nB', before: '- '), 'A\n- B');
    });

    test('nested lines keep their indent under the list', () {
      expect(adaptPastedMarkdown('Top\n  - nested', before: '  - item\n'), '  - Top\n    - nested');
    });

    test('headings and code are left as they are inside a list paste', () {
      expect(
        adaptPastedMarkdown('## Title\n```\ncode\n```\nText', before: '- a\n'),
        '## Title\n```\ncode\n```\n- Text',
      );
    });

    test('a list pasted after a paragraph starts after a blank line', () {
      expect(adaptPastedMarkdown('- one\n- two', before: 'A paragraph.\n'), '\n- one\n- two');
      expect(adaptPastedMarkdown('- one', before: 'A paragraph.'), '\n\n- one');
    });

    test('rendered bullets become Markdown items', () {
      expect(adaptPastedMarkdown('• one\n• two', before: ''), '- one\n- two');
    });

    test('text pasted into a paragraph is left as it is', () {
      expect(adaptPastedMarkdown('more words', before: 'Some '), 'more words');
      expect(adaptPastedMarkdown('Line one\nLine two', before: 'Intro\n\n'), 'Line one\nLine two');
    });
  });
}
