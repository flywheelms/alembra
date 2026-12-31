/// An undo history for a text editor that outlives the editor, so leaving
/// the Refinement tab and coming back keeps Ctrl+Z working.
library;

import 'package:flutter/services.dart';

/// The text and cursor after each edit, oldest first, with the place of the
/// one shown. Typing within [coalesce] of the last edit joins it, so Ctrl+Z
/// takes back a burst of typing at once, as editors do.
///
/// Flutter keeps a text field's own history inside the field, and on the web
/// the browser keeps it in an element that exists only while the field has
/// the focus, so neither survives the field being rebuilt or losing focus.
class EditHistory {
  EditHistory(TextEditingValue initial, {this.limit = 500, this.coalesce = const Duration(milliseconds: 600)})
    : _entries = [initial];

  final int limit;
  final Duration coalesce;

  /// The time edits are stamped with; tests replace it.
  static DateTime Function() clock = DateTime.now;

  final List<TextEditingValue> _entries;
  int _at = 0;
  DateTime? _lastEdit;

  TextEditingValue get current => _entries[_at];
  bool get canUndo => _at > 0;
  bool get canRedo => _at < _entries.length - 1;

  /// Records [value], the editor's text and cursor after a change. A change
  /// of the cursor alone updates where the cursor is, without a new step.
  void record(TextEditingValue value, {DateTime? now}) {
    final time = now ?? clock();
    if (value.text == current.text) {
      _entries[_at] = current.copyWith(selection: value.selection);
      return;
    }
    // Redo is lost once something new is typed.
    if (canRedo) _entries.removeRange(_at + 1, _entries.length);
    final last = _lastEdit;
    final join = last != null && time.difference(last) < coalesce && _at > 0;
    if (join) {
      _entries[_at] = value;
    } else {
      _entries.add(value);
      _at++;
      if (_entries.length > limit) {
        _entries.removeAt(0);
        _at--;
      }
    }
    _lastEdit = time;
  }

  /// Ends the current step: the next change starts a new one, as a toolbar
  /// edit or a copied-in answer always does, and what is typed after it.
  void seal() => _lastEdit = null;

  /// The value before the last step, or null when there is none.
  TextEditingValue? undo() {
    if (!canUndo) return null;
    _lastEdit = null;
    return _entries[--_at];
  }

  /// The value the last undo took back, or null when there is none.
  TextEditingValue? redo() {
    if (!canRedo) return null;
    _lastEdit = null;
    return _entries[++_at];
  }
}
