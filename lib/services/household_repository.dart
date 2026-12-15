import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/firestore_paths.dart';
import '../models/household.dart';
import '../models/household_account.dart';
import '../models/member.dart';
import 'household_failure.dart';

class HouseholdRepository {
  final FirebaseFirestore _db;
  final String Function() _inviteCode;
  final DateTime Function() _now;
  HouseholdRepository(
      {FirebaseFirestore? firestore,
      String Function()? inviteCode,
      DateTime Function()? now})
      : _db = firestore ?? FirebaseFirestore.instance,
        _inviteCode = inviteCode ?? _randomCode,
        _now = now ?? DateTime.now;

  static String _randomCode() {
    final random = Random.secure();
    return base64Url.encode(List.generate(24, (_) => random.nextInt(256)));
  }

  static bool validInviteCode(String code) =>
      RegExp(r'^[A-Za-z0-9_-]{22,64}$').hasMatch(code);
  DocumentReference<Map<String, dynamic>> _user(String uid) =>
      _db.doc(FirestorePaths.user(uid));
  DocumentReference<Map<String, dynamic>> _home(String hid) =>
      _db.doc(FirestorePaths.household(hid));
  DocumentReference<Map<String, dynamic>> _index(String uid, String hid) =>
      _db.doc(FirestorePaths.userHousehold(uid, hid));
  DocumentReference<Map<String, dynamic>> _member(String hid, String uid) =>
      _db.doc(FirestorePaths.householdMember(hid, uid));

  Stream<HouseholdAccount?> watchAccount(String uid) =>
      _user(uid).snapshots().map((doc) =>
          doc.exists ? HouseholdAccount.fromMap(doc.id, doc.data()!) : null);

  /// Collection-wide household queries are denied by the team's rules. The
  /// private membership index supplies IDs, each read by an individual listener.
  Stream<List<Household>> watchHouseholds(String uid) {
    late StreamController<List<Household>> controller;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? indexSubscription;
    final subscriptions =
        <String, StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>>{};
    final values = <String, Household>{};
    var ids = <String>{};
    var closed = false;
    void emit() {
      if (closed || ids.any((id) => !values.containsKey(id))) return;
      final list = ids.map((id) => values[id]!).toList()
        ..sort((a, b) => a.id.compareTo(b.id));
      controller.add(list);
    }

    controller = StreamController<List<Household>>(
      onListen: () {
        indexSubscription = _db
            .collection(FirestorePaths.userHouseholds(uid))
            .snapshots()
            .listen((snapshot) {
          if (closed) return;
          ids = snapshot.docs.map((doc) => doc.id).toSet();
          for (final id
              in subscriptions.keys.where((id) => !ids.contains(id)).toList()) {
            unawaited(subscriptions.remove(id)!.cancel());
            values.remove(id);
          }
          for (final id in ids) {
            if (subscriptions.containsKey(id)) continue;
            subscriptions[id] = _home(id).snapshots().listen((doc) {
              if (closed || !ids.contains(id)) return;
              if (!doc.exists) {
                controller.addError(const HouseholdFailure(
                    'A household in your membership list is missing. Ask the project owner to check it.'));
                return;
              }
              values[id] = Household.fromMap(doc.id, doc.data()!);
              emit();
            }, onError: (Object error) {
              if (!closed && ids.contains(id)) controller.addError(error);
            });
          }
          emit();
        }, onError: (Object error) {
          if (!closed) controller.addError(error);
        });
      },
      onCancel: () async {
        closed = true;
        await indexSubscription?.cancel();
        await Future.wait(
            subscriptions.values.map((subscription) => subscription.cancel()));
      },
    );
    return controller.stream;
  }

  Stream<List<Member>> watchMembers(Household home) => _db
      .collection(FirestorePaths.householdMembers(home.id))
      .snapshots()
      .map((snapshot) => snapshot.docs
          .map((doc) =>
              Member.fromMap(doc.id, doc.data(), ownerId: home.ownerId))
          .toList()
        ..sort((a, b) => a.name.compareTo(b.name)));

  Future<HouseholdAccount> _readAccount(Transaction tx, String uid) async {
    final doc = await tx.get(_user(uid));
    if (!doc.exists) {
      throw const HouseholdFailure(
          'Your profile is not ready. Finish account setup before managing a household.');
    }
    final account = HouseholdAccount.fromMap(uid, doc.data()!);
    if (account.name.trim().isEmpty) {
      throw const HouseholdFailure('Add a display name to your profile first.');
    }
    return account;
  }

  Map<String, dynamic> _invitation(String hid, String uid) => {
        'householdId': hid,
        'createdBy': uid,
        'expiresAt': Timestamp.fromDate(_now().add(const Duration(days: 30))),
      };
  String _newCode() {
    final code = _inviteCode();
    if (!validInviteCode(code)) {
      throw const HouseholdFailure(
          'Could not generate an invite code. Please try again.');
    }
    return code;
  }

  String _name(String name) {
    name = name.trim();
    if (name.isEmpty || name.length > 30) {
      throw const HouseholdFailure(
          'Use a household name between 1 and 30 characters.');
    }
    return name;
  }

  Future<String> createHousehold(
      String uid, String name, Currency currency) async {
    name = _name(name);
    final ref = _db.collection(FirestorePaths.households).doc();
    final code = _newCode();
    await _db.runTransaction((tx) async {
      final account = await _readAccount(tx, uid);
      // Do not read nonexistent households/invites: those reads are forbidden.
      // Fresh random IDs plus create-only invite rules prevent overwriting codes.
      tx.set(
          ref,
          Household(
                  id: ref.id,
                  ownerId: uid,
                  name: name,
                  currencyCode: currency.code,
                  currencySymbol: currency.symbol,
                  inviteCode: code)
              .toMap());
      tx.set(
          _member(ref.id, uid),
          Member(
                  id: uid,
                  name: account.name,
                  colorHex: account.colorHex,
                  isOwner: true)
              .toMap());
      tx.set(_index(uid, ref.id), {'joinedAt': FieldValue.serverTimestamp()});
      tx.set(_db.doc(FirestorePaths.invite(code)), _invitation(ref.id, uid));
      tx.update(_user(uid), {'activeHouseholdId': ref.id});
    });
    return ref.id;
  }

  Future<String> joinHousehold(String uid, String code) async {
    code = code.trim();
    if (!validInviteCode(code)) {
      throw const HouseholdFailure(
          'Paste the full invite code shared by the owner.');
    }
    return _db.runTransaction((tx) async {
      DocumentSnapshot<Map<String, dynamic>> invitation;
      try {
        invitation = await tx.get(_db.doc(FirestorePaths.invite(code)));
      } on FirebaseException catch (error) {
        if (error.code == 'permission-denied') {
          throw const HouseholdFailure(
              'This invite code is invalid or expired. Ask the owner for a fresh code.');
        }
        rethrow;
      }
      final data = invitation.data();
      final hid = data?['householdId'];
      final expiry = data?['expiresAt'];
      if (hid is! String ||
          hid.isEmpty ||
          hid.contains('/') ||
          expiry is! Timestamp ||
          !expiry.toDate().isAfter(_now())) {
        throw const HouseholdFailure(
            'This invite code is invalid or expired. Ask the owner for a fresh code.');
      }
      final index = await tx.get(_index(uid, hid));
      final account = await _readAccount(tx, uid);
      // Repeated joins preserve the original index/member join timestamps.
      if (!index.exists) {
        tx.set(
            _member(hid, uid),
            Member(
                    id: uid,
                    name: account.name,
                    colorHex: account.colorHex,
                    joinCode: code)
                .toMap());
        tx.set(_index(uid, hid), {'joinedAt': FieldValue.serverTimestamp()});
      }
      tx.update(_user(uid), {'activeHouseholdId': hid});
      return hid;
    });
  }

  Future<void> selectHousehold(String uid, String? hid) =>
      _user(uid).update({'activeHouseholdId': hid});

  Future<void> renameHousehold(String uid, String hid, String name) async {
    name = _name(name);
    await _db.runTransaction((tx) async {
      final doc = await tx.get(_home(hid));
      if (!doc.exists || doc.data()!['ownerId'] != uid) {
        throw const HouseholdFailure(
            'Only the owner can rename this household.');
      }
      tx.update(_home(hid), {'name': name});
    });
  }

  Future<void> refreshInvite(String uid, String hid) async {
    final code = _newCode();
    await _db.runTransaction((tx) async {
      final doc = await tx.get(_home(hid));
      if (!doc.exists || doc.data()!['ownerId'] != uid) {
        throw const HouseholdFailure(
            'Only the owner can refresh the invite code.');
      }
      final previous = doc.data()!['inviteCode'];
      if (previous == code) {
        throw const HouseholdFailure(
            'Could not generate a new invite code. Please try again.');
      }
      tx.set(_db.doc(FirestorePaths.invite(code)), _invitation(hid, uid));
      tx.update(_home(hid), {'inviteCode': code});
      if (previous is String && validInviteCode(previous)) {
        tx.delete(_db.doc(FirestorePaths.invite(previous)));
      }
    });
  }

  Future<void> removeMember(String actorId, String hid, String targetId,
      {bool leaving = false}) async {
    await _db.runTransaction((tx) async {
      final doc = await tx.get(_home(hid));
      if (!doc.exists) {
        throw const HouseholdFailure('This household is no longer available.');
      }
      final ownerId = doc.data()!['ownerId'];
      if (ownerId == targetId) {
        throw const HouseholdFailure(
            'The household owner cannot leave or be removed under the current household policy.');
      }
      final self = actorId == targetId;
      if ((self && !leaving) || (!self && ownerId != actorId)) {
        throw const HouseholdFailure(
            'Only the owner can remove another member.');
      }
      final target = await tx.get(_member(hid, targetId));
      HouseholdAccount? account;
      if (self) account = await _readAccount(tx, actorId);
      if (!target.exists) return;
      tx.delete(_member(hid, targetId));
      tx.delete(_index(targetId, hid));
      if (self && account?.activeHouseholdId == hid) {
        tx.update(_user(actorId), {'activeHouseholdId': null});
      }
      // Other users' private profiles and historical expenses are untouched.
    });
  }
}
