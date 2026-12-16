import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zt_reminders/zt_reminders.dart';

import '../notes/domain/note.dart';

import 'package:zerotrust_notes/l10n/l10n.dart';

/// A reminder the OS should show at [at], for the note [noteId].
@immutable
class ScheduledReminder {
  const ScheduledReminder({
    required this.noteId,
    required this.at,
    required this.title,
  });

  final String noteId;
  final DateTime at;

  /// The note's title. This is the only note text that leaves the vault:
  /// the OS has to hold it to show the reminder while Notes is locked.
  final String title;

  /// A stable 31-bit notification id per note.
  int get notificationId => notificationIdFor(noteId);

  /// FNV-1a over the note id ([ztReminderId]), so the id is the same on
  /// every run (String.hashCode isn't) and the same as before the move to
  /// zt_reminders.
  static int notificationIdFor(String noteId) => ztReminderId(noteId);

  /// Carried on the notification so a tap can open the note.
  String get payload => '$noteId|${at.toUtc().toIso8601String()}';

  static String? noteIdFromPayload(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    return payload.split('|').first;
  }

  /// The reminders [notes] want right now: future ones, outside Trash.
  static List<ScheduledReminder> fromNotes(
    Iterable<Note> notes,
    DateTime now,
  ) => [
    for (final note in notes)
      if (note.reminderAt != null &&
          !note.isTrashed &&
          note.reminderAt!.isAfter(now))
        ScheduledReminder(
          noteId: note.id,
          at: note.reminderAt!,
          title: note.title,
        ),
  ];

  /// What the phone is handed: the note's title (or "Reminder"), "Note
  /// reminder", on Notes' one channel, on the minute where allowed.
  ZtReminder toReminder() => ZtReminder.at(
    id: notificationId,
    at: at,
    title: title.trim().isEmpty ? currentL10n.reminder : title.trim(),
    body: currentL10n.noteReminder,
    payload: payload,
    channel: noteReminderChannel(),
    exact: true,
  );

  @override
  bool operator ==(Object other) =>
      other is ScheduledReminder &&
      other.noteId == noteId &&
      other.at.isAtSameMomentAs(at) &&
      other.title == title;

  @override
  int get hashCode => Object.hash(noteId, at.millisecondsSinceEpoch, title);
}

/// Notes' one notification channel. The id must never change: a new id is
/// a new channel, and the person's settings for this one would be lost.
ZtReminderChannel noteReminderChannel() => ZtReminderChannel(
  id: 'note_reminders',
  name: currentL10n.reminderChannel,
  description: currentL10n.reminderChannelDesc,
  importance: Importance.high,
  priority: Priority.high,
  category: AndroidNotificationCategory.reminder,
  // The lock screen shows "Note reminder", not the note's title.
  visibility: NotificationVisibility.private,
);

/// Note reminders on the phone (zt_reminders): the sync against pending
/// reminders, permission and taps. In memory on web and desktop.
final noteRemindersProvider = Provider<ZtReminders>(
  (ref) => ZtReminders.forThisPlatform(),
);

/// Makes the phone's pending reminders exactly [reminders].
Future<void> syncNoteReminders(
  ZtReminders phone,
  List<ScheduledReminder> reminders,
) => phone.sync([for (final reminder in reminders) reminder.toReminder()]);

/// Note ids from reminder taps, the one that launched the app first.
Stream<String> noteReminderTaps(ZtReminders phone) => phone.taps
    .map((tap) => ScheduledReminder.noteIdFromPayload(tap.payload))
    .where((id) => id != null)
    .cast<String>();
