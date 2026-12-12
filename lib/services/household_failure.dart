import 'package:firebase_core/firebase_core.dart';

class HouseholdFailure implements Exception {
  final String message;
  const HouseholdFailure(this.message);
  @override
  String toString() => message;
}

String householdError(Object error) {
  if (error is HouseholdFailure) return error.message;
  if (error is FirebaseException) {
    return switch (error.code) {
      'permission-denied' =>
        'Access was denied. Your membership may no longer be active, or the project access rules need checking.',
      'unavailable' ||
      'deadline-exceeded' ||
      'network-request-failed' =>
        'Could not connect. Check your connection and try again.',
      'unauthenticated' => 'Please sign in again to continue.',
      'not-found' => 'This household or record is no longer available.',
      _ => 'Could not complete the household request. Please try again.',
    };
  }
  return 'Could not complete the household request. Please try again.';
}
