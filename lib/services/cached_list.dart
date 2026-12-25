import 'package:cloud_firestore/cloud_firestore.dart';

/// A list read from Firestore, plus whether it came from the device's cache.
///
/// [isFromCache] is true when Firestore could not reach the server and
/// answered from the copy it keeps on the device (offline). Screens use it to
/// show the OfflineBanner ("Offline · showing saved data").
class CachedList<T> {
  final List<T> items;
  final bool isFromCache;

  const CachedList(this.items, {required this.isFromCache});
}

/// Live stream of model objects for [query], each event saying whether the
/// data is from the cache or from the server.
///
/// `includeMetadataChanges: true` makes Firestore send a new event when only
/// the connection state changes (offline → online), so the banner disappears
/// as soon as the server answers again.
///
/// Any repository can use this, for example:
///   watchCached(_items(householdId), InventoryItem.fromMap)
Stream<CachedList<T>> watchCached<T>(
  Query<Map<String, dynamic>> query,
  T Function(String id, Map<String, dynamic> data) fromMap,
) {
  return query.snapshots(includeMetadataChanges: true).map(
        (snapshot) => CachedList<T>(
          snapshot.docs.map((doc) => fromMap(doc.id, doc.data())).toList(),
          isFromCache: snapshot.metadata.isFromCache,
        ),
      );
}
