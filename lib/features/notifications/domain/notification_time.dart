import 'package:easy_localization/easy_localization.dart';

/// Relative time in the last 24 hours. Null when the date is clearer.
String? notificationRelativePhrase(DateTime date, {DateTime? now}) {
  final diff = (now ?? DateTime.now()).difference(date);

  if (diff.inMinutes < 1) return 'notifications.inbox.time_now'.tr();
  if (diff.inHours < 1) {
    return 'notifications.inbox.time_minutes'
        .tr(namedArgs: {'n': '${diff.inMinutes}'});
  }
  if (diff.inHours < 24) {
    return 'notifications.inbox.time_hours'
        .tr(namedArgs: {'n': '${diff.inHours}'});
  }
  return null;
}

String notificationAbsoluteStamp(DateTime date) {
  return DateFormat('dd/MM/yyyy HH:mm').format(date.toLocal());
}

String notificationInboxTime(DateTime date, {DateTime? now}) {
  return notificationRelativePhrase(date, now: now) ??
      notificationAbsoluteStamp(date).split(' ').first;
}

/// Absolute stamp, plus a relative phrase only when it adds information.
String notificationReceivedLabel(DateTime date, {DateTime? now}) {
  final absolute = notificationAbsoluteStamp(date);
  final relative = notificationRelativePhrase(date, now: now);
  if (relative == null) return absolute;
  return '$absolute · $relative';
}
