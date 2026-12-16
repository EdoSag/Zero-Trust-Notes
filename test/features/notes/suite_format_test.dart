import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zero_trust_core/zero_trust_core.dart';
import 'package:zerotrust_notes/src/features/notebooks/domain/notebook.dart';
import 'package:zerotrust_notes/src/features/notes/domain/checklist_item.dart';
import 'package:zerotrust_notes/src/features/notes/domain/note.dart';
import 'package:zerotrust_notes/src/features/tags/domain/tag.dart';
import 'package:zt_suite_items/zt_suite_items.dart';

/// Other Zero-Trust apps read and create Notes' items with the shared
/// reader in zt_suite_items. These tests keep Notes' item format and that
/// reader in step.
void main() {
  final updated = DateTime.utc(2026, 3, 4, 5, 6);

  // Items are stored and synced as JSON text.
  Map<String, Object?> stored(Map<String, Object?> json) =>
      (jsonDecode(jsonEncode(json)) as Map).cast<String, Object?>();

  test('the shared reader reads a plain note as Notes writes it', () {
    final note = Note(
      id: 'n1',
      notebookId: null,
      title: 'Groceries',
      body: '  Milk and bread  ',
      createdAt: DateTime.utc(2026),
      updatedAt: updated,
    );

    final read = SuiteNote.fromItem('n1', stored(note.toItemJson()), updated)!;

    expect(read.id, 'n1');
    expect(read.title, 'Groceries');
    expect(read.body, 'Milk and bread');
    expect(read.notebookId, isNull);
    expect(read.tagIds, isEmpty);
    expect(read.checklist, isEmpty);
    expect(read.pinned, isFalse);
    expect(read.archived, isFalse);
    expect(read.locked, isFalse);
    expect(read.trashed, isFalse);
    expect(read.isLive, isTrue);
    expect(read.updatedAt, updated);
  });

  test('the shared reader reads every field it knows from a full note', () {
    final note = Note(
      id: 'n2',
      notebookId: 'nb1',
      title: 'Trip',
      body: 'Pack',
      createdAt: DateTime.utc(2026),
      updatedAt: updated,
      tagIds: const ['t1', 't2'],
      pinned: true,
      archived: true,
      locked: true,
      trashedAt: DateTime.utc(2026, 2),
      checklist: const [
        ChecklistItem(id: 'c1', text: 'Passport'),
        ChecklistItem(id: 'c2', text: 'Charger', checked: true),
        ChecklistItem(id: 'c3', text: ''),
      ],
    );

    final read = SuiteNote.fromItem('n2', stored(note.toItemJson()), updated)!;

    expect(read.notebookId, 'nb1');
    expect(read.tagIds, ['t1', 't2']);
    expect(read.checklist, ['Passport', 'Charger']);
    expect(read.pinned, isTrue);
    expect(read.archived, isTrue);
    expect(read.locked, isTrue);
    expect(read.trashed, isTrue);
    expect(read.isLive, isFalse);
  });

  test('notebooks and tags are not read as notes', () {
    const notebook = Notebook(id: 'nb1', name: 'Work');
    const tag = Tag(id: 't1', name: 'Urgent');

    expect(
      SuiteNote.fromItem('nb1', stored(notebook.toItemJson()), updated),
      isNull,
    );
    expect(SuiteNote.fromItem('t1', stored(tag.toItemJson()), updated), isNull);
  });

  test('a note another app creates reads in Notes as a plain note', () {
    final json = SuiteNote.newJson(
      title: 'From Calendar',
      body: 'Agenda',
      now: DateTime.utc(2026, 5),
    );

    final note = Note.fromItem(
      LocalItem(itemId: 'x1', json: stored(json), updatedAt: updated),
    );

    expect(note.title, 'From Calendar');
    expect(note.body, 'Agenda');
    expect(note.notebookId, isNull);
    expect(note.tagIds, isEmpty);
    expect(note.createdAt, DateTime.utc(2026, 5));
    expect(note.pinned, isFalse);
    expect(note.isTrashed, isFalse);
    expect(note.isChecklist, isFalse);
    expect(note.extra, isEmpty);
    // Written back, it is the same JSON: nothing is added or lost.
    expect(note.toItemJson(), stored(json));
  });
}
