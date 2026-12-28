import 'dart:async';

import 'package:flutter/foundation.dart';

/// Helpers so inventory and shopping saves never "load forever" offline.
///
/// Without a connection Firestore keeps a write on the device (the lists show
/// it at once) but never confirms it, so `await write` would wait until the
/// phone is online again. These helpers stop waiting and report whether the
/// server confirmed the change (`true`) or it is only saved on the device for
/// now (`false`, it is sent to Firestore automatically later).

/// How long a save waits for the server before it counts as "saved offline".
const Duration kServerTimeout = Duration(seconds: 4);

/// Waits until the server confirms [write]; returns false when [timeout]
/// passes first. Firestore errors (for example permission-denied) are passed on.
Future<bool> waitForServer(Future<void> write, {Duration timeout = kServerTimeout}) async {
  try {
    await write.timeout(timeout);
    return true;
  } on TimeoutException {
    write.ignore(); // a late error must not crash the app
    return false;
  }
}

/// Starts [write] without waiting for the server, for when we already know the
/// app is offline. Returns false ("will sync when online").
bool saveWithoutWaiting(Future<void> write, String what) {
  unawaited(write.then<void>(
    (_) {},
    onError: (Object e) => debugPrint('Offline save of $what failed: $e'),
  ));
  return false;
}
