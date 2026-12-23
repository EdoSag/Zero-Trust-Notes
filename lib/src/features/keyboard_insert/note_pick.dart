import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zerotrust_notes/l10n/l10n.dart';
import 'package:zt_keyboard_pick/zt_keyboard_pick.dart';

import '../notes/application/notes_providers.dart';
import '../notes/domain/note.dart';

/// One line of a Markdown note body as the text to type: the marks that
/// only shape the line are dropped (heading, bullet, number, quote, task
/// box, `**bold**`, `~~struck~~`, `` `code` ``, links keep their label).
/// Everything else stays exactly as written, so an identifier such as
/// `account_ab_cd` or a password with `*` in it is typed unchanged.
String pickTextOfBodyLine(String line) {
  return line
      .replaceFirst(RegExp(r'^\s*#{1,6}\s+'), '')
      .replaceFirst(RegExp(r'^\s*>\s?'), '')
      .replaceFirst(RegExp(r'^\s*(?:[-*+]|\d+\.)\s+'), '')
      .replaceFirst(RegExp(r'^\s*\[( |x|X)\]\s?'), '')
      .replaceAllMapped(RegExp(r'!?\[([^\]]*)\]\([^)]*\)'), (m) => m[1] ?? '')
      .replaceAllMapped(RegExp(r'\*\*(.+?)\*\*'), (m) => m[1] ?? '')
      .replaceAllMapped(RegExp(r'~~(.+?)~~'), (m) => m[1] ?? '')
      .replaceAllMapped(RegExp(r'`([^`]+)`'), (m) => m[1] ?? '')
      .trim();
}

/// The lines of [note] that ZT Keyboard can type: the title, then every
/// non-empty line of the text or checklist, without repeats. The title and
/// checklist items are plain text and are typed exactly as written; lines
/// of the Markdown text go through [pickTextOfBodyLine].
List<String> pickLinesOf(Note note) {
  final lines = <String>[];
  final seen = <String>{};
  void add(String text) {
    if (text.isNotEmpty && seen.add(text)) lines.add(text);
  }

  add(note.title.trim());
  final checklist = note.checklist;
  if (checklist != null) {
    for (final item in checklist) {
      add(item.text.trim());
    }
  } else {
    var fenced = false;
    for (final line in note.body.split('\n')) {
      // Code fences are marks; what is between them is typed as written.
      if (line.trimLeft().startsWith('```')) {
        fenced = !fenced;
        continue;
      }
      add(fenced ? line.trim() : pickTextOfBodyLine(line));
    }
  }
  return lines;
}

/// The notes the keyboard may be handed a line of: not locked (those ask
/// for the phone's lock before they open), not archived, with something to
/// type, and holding [query] in the title or text.
List<Note> pickableNotes(List<Note> notes, String query) {
  final needle = query.trim().toLowerCase();
  return [
    for (final note in notes)
      if (!note.locked && !note.archived && !note.isTrashed)
        if (pickLinesOf(note) case final lines
            when lines.isNotEmpty &&
                (needle.isEmpty || lines.any((line) => line.toLowerCase().contains(needle))))
          note,
  ];
}

/// ZT Keyboard's "Insert from ZT apps" key opened Notes. Called once the
/// vault is unlocked: when this screen was opened for a pick (the Android
/// side, `ZtKeyboardPick.onCreate` in MainActivity, already checked that
/// the asking app is signed with this app's own key), opens
/// [NotesPickPage] and hands back the one text the user tapped, or
/// nothing when they go back. Returns whether there was a pick.
Future<bool> takeNotesKeyboardPick(BuildContext context) =>
    ztTakeKeyboardPick(context, (_) => const NotesPickPage());

/// The rows of the pick page for [notes] and the text in the search field:
/// a row per pickable note (its title, or "Untitled", and the rest of its
/// lines), and a tap opens a sheet with "Whole note" (when there is more
/// than one line) and every line.
List<ZtPickSection> notePickSections(
  List<Note> notes,
  String query, {
  required String untitled,
  required String wholeNote,
}) => [
  ZtPickSection(
    entries: [
      for (final note in pickableNotes(notes, query))
        _noteEntry(note, untitled: untitled, wholeNote: wholeNote),
    ],
  ),
];

ZtPickEntry _noteEntry(Note note, {required String untitled, required String wholeNote}) {
  final lines = pickLinesOf(note);
  final hasTitle = note.title.trim().isNotEmpty;
  return ZtPickEntry(
    title: hasTitle ? lines.first : untitled,
    subtitle: lines.skip(hasTitle ? 1 : 0).join(' '),
    choices: [
      if (lines.length > 1)
        ZtPickEntry(title: wholeNote, leading: const Icon(Icons.notes), text: lines.join('\n')),
      for (final line in lines) ZtPickEntry.value(line, icon: Icons.short_text),
    ],
  );
}

/// Opened by ZT Keyboard's "Insert from ZT apps" key, once the vault is
/// unlocked: the user taps a note and then the line to type. The shared
/// pick page (`ZtPickPage`) with Notes' own notes and words; pops with
/// that text, or with nothing when the user goes back.
class NotesPickPage extends ConsumerWidget {
  const NotesPickPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final notesAsync = ref.watch(notesListProvider);
    final all = notesAsync.value ?? const <Note>[];
    final error = notesAsync.hasError ? notesAsync.error : null;
    final hidesLocked = all.any((note) => note.locked && !note.isTrashed);
    return ZtPickPage(
      title: l10n.insertIntoKeyboard,
      searchHint: l10n.searchNotes,
      hint: l10n.insertPickHint,
      loading: error == null && !notesAsync.hasValue,
      // A note with a single line still opens its sheet, as before.
      oneChoiceAtOnce: false,
      emptyText: (_) => error != null
          ? l10n.failedNotes('$error')
          : hidesLocked
          ? '${l10n.insertNoNotes}\n${l10n.insertLockedHidden}'
          : l10n.insertNoNotes,
      sections: (query) => error != null
          ? const []
          : notePickSections(
              all,
              query,
              untitled: l10n.untitled,
              wholeNote: l10n.insertWholeNote,
            ),
    );
  }
}
