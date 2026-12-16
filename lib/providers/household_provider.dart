import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/household.dart';
import '../models/household_account.dart';
import '../models/member.dart';
import '../services/household_failure.dart';
import '../services/household_repository.dart';

/// Shared household state. Auth supplies a real Firebase UID through bind().
class HouseholdProvider extends ChangeNotifier {
  final HouseholdRepository _repository;
  HouseholdProvider({HouseholdRepository? repository})
      : _repository = repository ?? HouseholdRepository();
  StreamSubscription<HouseholdAccount?>? _accountSubscription;
  StreamSubscription<List<Household>>? _homesSubscription;
  StreamSubscription<List<Member>>? _membersSubscription;
  String? _uid;
  HouseholdAccount? _account;
  List<Household> _households = const [];
  List<Member> _members = const [];
  Household? _household;
  String? _requestedId;
  bool _profileLoading = false;
  bool _homesLoading = false;
  bool _membersLoading = false;
  bool _isBusy = false;
  String? _profileError;
  String? _homesError;
  String? _membersError;
  String? _actionError;
  String? _notice;
  int _generation = 0;
  int _memberGeneration = 0;
  bool _disposed = false;

  String? get userId => _uid;
  String? get currentUserId => _uid;
  HouseholdAccount? get account => _account;
  Household? get household => _household;
  String? get householdId => _household?.id;
  String? get activeHouseholdId => householdId;
  List<Household> get households => List.unmodifiable(_households);
  List<Member> get members => List.unmodifiable(_members);
  bool get isOwner => _uid != null && _household?.ownerId == _uid;
  bool get isLoading => _profileLoading || _homesLoading;
  bool get membersLoading => _membersLoading;
  bool get isBusy => _isBusy;
  String? get error => _profileError ?? _homesError;
  String? get membersError => _membersError;
  String? get actionError => _actionError;

  /// Integrates with any auth provider; no hard-coded or demo user ID is used.
  void bind({required String? userId}) {
    if (_uid == userId) return;
    _subscribe(userId);
  }

  void _subscribe(String? uid) {
    final generation = ++_generation;
    _memberGeneration++;
    unawaited(_accountSubscription?.cancel());
    unawaited(_homesSubscription?.cancel());
    unawaited(_membersSubscription?.cancel());
    _accountSubscription = null;
    _homesSubscription = null;
    _membersSubscription = null;
    _uid = uid;
    _account = null;
    _household = null;
    _requestedId = null;
    _households = const [];
    _members = const [];
    _profileError = _homesError = _membersError = _actionError = _notice = null;
    _profileLoading = _homesLoading = uid != null;
    _membersLoading = _isBusy = false;
    notifyListeners();
    if (uid == null) return;
    _accountSubscription = _repository.watchAccount(uid).listen((account) {
      if (_disposed || generation != _generation) return;
      final changed = account?.activeHouseholdId != _account?.activeHouseholdId;
      _account = account;
      _profileLoading = false;
      _profileError = account == null
          ? 'Your profile is not ready. Finish account setup before managing a household.'
          : null;
      if (changed) _requestedId = account?.activeHouseholdId;
      _chooseHousehold();
      notifyListeners();
    }, onError: (Object error) {
      if (_disposed || generation != _generation) return;
      _profileLoading = false;
      _profileError = householdError(error);
      _account = null;
      _clearActive();
      notifyListeners();
    });
    _homesSubscription = _repository.watchHouseholds(uid).listen((homes) {
      if (_disposed || generation != _generation) return;
      _households = List.of(homes);
      _homesLoading = false;
      _homesError = null;
      _chooseHousehold();
      notifyListeners();
    }, onError: (Object error) {
      if (_disposed || generation != _generation) return;
      _homesLoading = false;
      _homesError = householdError(error);
      _households = const [];
      _clearActive();
      notifyListeners();
    });
  }

  void _clearActive() {
    _household = null;
    _members = const [];
    _membersLoading = false;
    _membersError = null;
    _memberGeneration++;
    unawaited(_membersSubscription?.cancel());
    _membersSubscription = null;
  }

  void _chooseHousehold() {
    if (_account == null || _homesError != null) {
      _clearActive();
      return;
    }
    final preferred = _households.where((home) => home.id == _requestedId);
    final next = preferred.isNotEmpty
        ? preferred.first
        : _households.isEmpty
            ? null
            : _households.first;
    final changed =
        next?.id != _household?.id || next?.ownerId != _household?.ownerId;
    _household = next;
    if (changed) _watchMembers();
  }

  void _watchMembers() {
    final generation = ++_memberGeneration;
    unawaited(_membersSubscription?.cancel());
    _membersSubscription = null;
    _members = const [];
    _membersError = null;
    _membersLoading = _household != null;
    if (_household == null) return;
    _membersSubscription =
        _repository.watchMembers(_household!).listen((members) {
      if (_disposed || generation != _memberGeneration) return;
      _members = List.of(members);
      _membersLoading = false;
      _membersError = null;
      notifyListeners();
    }, onError: (Object error) {
      if (_disposed || generation != _memberGeneration) return;
      _members = const [];
      _membersLoading = false;
      _membersError = householdError(error);
      notifyListeners();
    });
  }

  void retry() => _subscribe(_uid);
  void retryMembers() {
    _watchMembers();
    notifyListeners();
  }

  String? takeNotice() {
    final notice = _notice;
    _notice = null;
    return notice;
  }

  Future<bool> _run(
      Future<void> Function(String uid) action, String message) async {
    if (_isBusy || _uid == null) return false;
    final uid = _uid!;
    final generation = _generation;
    _isBusy = true;
    _actionError = null;
    notifyListeners();
    try {
      await action(uid);
      if (_disposed || generation != _generation) return false;
      _notice = message;
      return true;
    } catch (error) {
      if (!_disposed && generation == _generation) {
        _actionError = householdError(error);
      }
      return false;
    } finally {
      if (!_disposed && generation == _generation) {
        _isBusy = false;
        notifyListeners();
      }
    }
  }

  Future<bool> createHousehold(String name, Currency currency) {
    final generation = _generation;
    return _run((uid) async {
      final id = await _repository.createHousehold(uid, name, currency);
      if (!_disposed && generation == _generation && _uid == uid) {
        _requestedId = id;
        _chooseHousehold();
      }
    }, 'Household created');
  }

  Future<bool> joinHousehold(String code) {
    final generation = _generation;
    return _run((uid) async {
      final id = await _repository.joinHousehold(uid, code);
      if (!_disposed && generation == _generation && _uid == uid) {
        _requestedId = id;
        _chooseHousehold();
      }
    }, 'Household joined');
  }

  Future<bool> switchHousehold(String id) async {
    final generation = _generation;
    if (!_households.any((home) => home.id == id)) return false;
    if (_household?.id == id) return true;
    return _run((uid) async {
      await _repository.selectHousehold(uid, id);
      if (!_disposed && generation == _generation && _uid == uid) {
        _requestedId = id;
        _chooseHousehold();
      }
    }, 'Household switched');
  }

  String get _requireHousehold {
    final id = householdId;
    if (id == null) throw const HouseholdFailure('Select a household first.');
    return id;
  }

  Future<bool> renameHousehold(String name) {
    final id = householdId;
    return _run(
        (uid) =>
            _repository.renameHousehold(uid, id ?? _requireHousehold, name),
        'Household renamed');
  }

  Future<bool> refreshInvite() {
    final id = householdId;
    return _run(
        (uid) => _repository.refreshInvite(uid, id ?? _requireHousehold),
        'Invite code refreshed');
  }

  Future<bool> removeMember(String targetId) {
    final id = householdId;
    return _run(
        (uid) =>
            _repository.removeMember(uid, id ?? _requireHousehold, targetId),
        'Member removed');
  }

  Future<bool> leaveHousehold() {
    final id = householdId;
    return _run(
        (uid) => _repository.removeMember(uid, id ?? _requireHousehold, uid,
            leaving: true),
        'You left the household');
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _memberGeneration++;
    unawaited(_accountSubscription?.cancel());
    unawaited(_homesSubscription?.cancel());
    unawaited(_membersSubscription?.cancel());
    super.dispose();
  }
}
