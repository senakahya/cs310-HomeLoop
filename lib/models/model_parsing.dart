/// Small helpers that turn values read from Firestore into typed fields.
/// A missing or wrongly typed field returns a fallback instead of throwing,
/// so one bad document cannot crash a screen.
library;

String parseString(Object? value, [String fallback = '']) {
  if (value is String) return value;
  if (value == null) return fallback;
  return value.toString();
}

double parseDouble(Object? value, [double fallback = 0]) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? fallback;
  return fallback;
}

bool parseBool(Object? value, [bool fallback = false]) {
  if (value is bool) return value;
  return fallback;
}

/// Accepts a Firestore Timestamp, a DateTime, an ISO string or milliseconds.
/// Models stay independent of the Firebase package, so a Timestamp is
/// recognised by its toDate() method.
DateTime? parseDate(Object? value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value);
  if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
  try {
    final date = (value as dynamic).toDate();
    if (date is DateTime) return date;
  } catch (_) {
    // Not a Timestamp: treat as "no date".
  }
  return null;
}
