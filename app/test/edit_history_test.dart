// The Refinement's own undo history, which outlives the editor.

import 'package:alembra/state/edit_history.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

TextEditingValue v(String text, [int? at]) => TextEditingValue(
  text: text,
  selection: TextSelection.collapsed(offset: at ?? text.length),
);

void main() {
  final t0 = DateTime(2026, 12, 31, 9);
  DateTime at(int ms) => t0.add(Duration(milliseconds: ms));

  test('undo and redo step through edits; a burst of typing is one step', () {
    final h = EditHistory(v(''));
    expect(h.canUndo, isFalse);
    h.record(v('H'), now: at(0));
    h.record(v('He'), now: at(100));
    h.record(v('Hello'), now: at(300)); // one burst
    h.record(v('Hello world'), now: at(2000)); // a pause: a new step
    expect(h.undo()!.text, 'Hello');
    expect(h.undo()!.text, '');
    expect(h.undo(), isNull);
    expect(h.redo()!.text, 'Hello');
    expect(h.redo()!.text, 'Hello world');
    expect(h.redo(), isNull);
  });

  test('typing after an undo drops what could be redone', () {
    final h = EditHistory(v('a'));
    h.record(v('ab'), now: at(0));
    h.record(v('abc'), now: at(2000));
    h.undo();
    h.record(v('abX'), now: at(2100));
    expect(h.canRedo, isFalse);
    expect(h.undo()!.text, 'ab', reason: 'the edit after an undo is its own step');
  });

  test('moving the cursor alone is not a step, but undo puts the cursor back', () {
    final h = EditHistory(v('one two'));
    h.record(v('one two', 3), now: at(0));
    expect(h.canUndo, isFalse);
    h.record(v('one, two', 4), now: at(2000));
    expect(h.undo(), v('one two', 3));
  });

  test('the oldest steps go past the limit', () {
    final h = EditHistory(v(''), limit: 3);
    for (var i = 1; i <= 5; i++) {
      h.record(v('$i'), now: at(i * 1000));
    }
    expect(h.undo()!.text, '4');
    expect(h.undo()!.text, '3');
    expect(h.undo(), isNull);
  });
}
