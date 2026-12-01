import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import '../../../../core/utils/committee_helper.dart';
import '../../../auth/data/models/user_model.dart';
import '../../../auth/data/models/admin_model.dart';
import '../../data/repositories/admin_repository.dart';

/// AdminProvider manages state and user approval processes for the admin dashboard.
class AdminProvider extends ChangeNotifier {
  final AdminRepository _adminRepository;
  final SharedPreferences _prefs;

  static const String _cachedAdminKey = 'cached_current_admin';

  AdminProvider({
    required AdminRepository adminRepository,
    required SharedPreferences prefs,
  }) : _adminRepository = adminRepository,
       _prefs = prefs;

  AdminModel? _currentAdmin;
  List<AdminModel> _admins = [];
  List<String> _zones = [];
  List<String> _designations = [];

  List<UserModel> _pendingUsers = [];
  List<UserModel> _approvedUsers = [];
  List<UserModel> _rejectedUsers = [];
  String _selectedZoneFilter = 'All Zones';
  bool _isLoading = false;
  String? _error;

  // Cache base64 profile images by User UID to avoid redundant Firestore reads
  final Map<String, String> _userImages = {};
  final Set<String> _loadingImageUids = {};

  AdminModel? get currentAdmin => _currentAdmin;
  bool get isZonalAdmin =>
      _currentAdmin != null && _currentAdmin!.role == 'zonal_admin';
  String? get zonalAdminZone => _currentAdmin?.zone;
  List<AdminModel> get admins => _admins;
  List<String> get zones => _zones;
  List<String> get designations => _designations;
  String get selectedZoneFilter {
    if (isZonalAdmin && zonalAdminZone != null && zonalAdminZone!.isNotEmpty) {
      return zonalAdminZone!;
    }
    return _selectedZoneFilter;
  }

  void setSelectedZoneFilter(String zone) {
    if (isZonalAdmin) {
      _selectedZoneFilter = zonalAdminZone ?? '';
      return;
    }
    _selectedZoneFilter = zone;
    notifyListeners();
  }

  /// Helper to check if a user's zone matches the target zone
  bool _matchesZone(String? userZone, String targetZone) {
    if (targetZone.trim().isEmpty || targetZone == 'All Zones') {
      return true;
    }
    if (userZone == null || userZone.trim().isEmpty || userZone == 'null') {
      return false;
    }
    final uZone = userZone.trim().toLowerCase();
    final tZone = targetZone.trim().toLowerCase();
    if (uZone == tZone) return true;

    // Compare without the word 'zone'
    final uClean = uZone.replaceAll(RegExp(r'\bzone\b'), '').trim();
    final tClean = tZone.replaceAll(RegExp(r'\bzone\b'), '').trim();
    if (uClean.isNotEmpty && tClean.isNotEmpty && uClean == tClean) {
      return true;
    }

    // Word boundary match
    final query = tClean.isNotEmpty ? tClean : tZone;
    final regex = RegExp(r'\b' + RegExp.escape(query) + r'\b');
    return regex.hasMatch(uZone);
  }

  List<UserModel> get pendingUsers {
    if (isZonalAdmin) {
      return []; // Zonal Admins do not manage pending registration requests (handled by Super Admin)
    }
    if (_selectedZoneFilter == 'All Zones' || _selectedZoneFilter.isEmpty) {
      return _pendingUsers;
    }
    final targetZone = _selectedZoneFilter.trim();
    debugPrint(
      'Filtering pending users for selected zone filter: "$targetZone"',
    );
    final filtered = _pendingUsers
        .where((u) => _matchesZone(u.zone, targetZone))
        .toList();
    debugPrint('Filtered pending users count: ${filtered.length}');
    return filtered;
  }

  List<UserModel> get approvedUsers {
    debugPrint(
      'approvedUsers called. Total raw users: ${_approvedUsers.length}',
    );
    if (isZonalAdmin) {
      final zone = zonalAdminZone;
      if (zone == null || zone.trim().isEmpty) return [];
      final filtered = _approvedUsers
          .where((u) => _matchesZone(u.zone, zone))
          .toList();
      debugPrint(
        'Zonal Admin ($zone) approved users count: ${filtered.length}',
      );
      return filtered;
    }
    if (_selectedZoneFilter == 'All Zones' || _selectedZoneFilter.isEmpty) {
      return _approvedUsers;
    }
    final targetZone = _selectedZoneFilter.trim();
    debugPrint(
      'Filtering approved users for selected zone filter: "$targetZone"',
    );
    final filtered = _approvedUsers
        .where((u) => _matchesZone(u.zone, targetZone))
        .toList();
    debugPrint('Filtered approved users count: ${filtered.length}');
    return filtered;
  }

  List<UserModel> get rawApprovedUsers => _approvedUsers;

  List<UserModel> get rejectedUsers {
    if (isZonalAdmin) {
      return []; // Zonal Admins only see active approved zone members
    }
    if (_selectedZoneFilter == 'All Zones' || _selectedZoneFilter.isEmpty) {
      return _rejectedUsers;
    }
    final targetZone = _selectedZoneFilter.trim();
    return _rejectedUsers
        .where((u) => _matchesZone(u.zone, targetZone))
        .toList();
  }

  bool get isLoading => _isLoading;
  String? get error => _error;
  Map<String, String> get userImages => _userImages;

  bool isImageLoading(String uid) => _loadingImageUids.contains(uid);

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void _setError(String? value) {
    _error = value;
    notifyListeners();
  }

  Future<void> _ensureAuthSession() async {
    if (Firebase.apps.isNotEmpty && FirebaseAuth.instance.currentUser == null) {
      await FirebaseAuth.instance.signInAnonymously();
    }
  }

  /// Checks and restores the active admin session from local storage.
  Future<void> checkAdminSession() async {
    _setError(null);
    try {
      final jsonStr = _prefs.getString(_cachedAdminKey);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final decoded = jsonDecode(jsonStr);
        _currentAdmin = AdminModel.fromJson(Map<String, dynamic>.from(decoded));
        if (_currentAdmin?.role == 'zonal_admin' &&
            _currentAdmin?.zone != null &&
            _currentAdmin!.zone!.isNotEmpty) {
          _selectedZoneFilter = _currentAdmin!.zone!;
        }
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Failed to load cached admin session: $e');
    }
  }

  /// Logs in administrative credentials.
  Future<bool> loginAdmin(
    String username,
    String password, {
    String? allowedRole,
  }) async {
    _setLoading(true);
    _setError(null);
    try {
      final admin = await _adminRepository.getAdminByUsername(username);
      if (admin != null && admin.password == password) {
        if (allowedRole != null && admin.role != allowedRole) {
          if (allowedRole == 'zonal_admin' && admin.role == 'super_admin') {
            _setError(
              'Access denied: Please use the Super Admin login portal.',
            );
          } else if (allowedRole == 'super_admin' &&
              admin.role == 'zonal_admin') {
            _setError(
              'Access denied: Please use the Zonal Admin login portal.',
            );
          } else {
            _setError('Access denied: Unauthorized role.');
          }
          return false;
        }
        _currentAdmin = admin;
        if (admin.role == 'zonal_admin' &&
            admin.zone != null &&
            admin.zone!.isNotEmpty) {
          _selectedZoneFilter = admin.zone!;
        } else {
          _selectedZoneFilter = 'All Zones';
        }

        // Cache admin session details locally
        final jsonStr = jsonEncode(admin.toJson());
        await _prefs.setString(_cachedAdminKey, jsonStr);

        notifyListeners();
        return true;
      }
      _setError('Invalid username or password.');
      return false;
    } catch (e) {
      _setError('Login failed: ${e.toString()}');
      return false;
    } finally {
      _setLoading(false);
    }
  }

  /// Clears active admin session.
  void logoutAdmin() {
    _currentAdmin = null;
    _selectedZoneFilter = 'All Zones';
    _prefs.remove(_cachedAdminKey);
    notifyListeners();
  }

  /// Fetches pending registrations from database.
  Future<void> fetchPendingUsers() async {
    print('🚀 [AdminProvider] fetchPendingUsers() triggered');
    _setLoading(true);
    _setError(null);
    try {
      await _ensureAuthSession();
      _pendingUsers = await _adminRepository.getPendingUsers();
      print(
        '📥 [AdminProvider] _pendingUsers populated with ${_pendingUsers.length} raw items.',
      );
    } catch (e) {
      print('❌ [AdminProvider] fetchPendingUsers error: $e');
      _setError('Failed to fetch pending users: ${e.toString()}');
    } finally {
      _setLoading(false);
    }
  }

  /// Approves a registration request.
  Future<bool> approveUser(String uid) async {
    _setError(null);
    try {
      final reviewerName = _currentAdmin != null
          ? (_currentAdmin!.role == 'super_admin'
                ? 'Super Admin (${_currentAdmin!.username})'
                : '${_currentAdmin!.username} (Zonal Admin)')
          : 'Admin';
      final reviewerId = _currentAdmin?.username ?? 'admin';
      final reviewedAtStr = DateFormat(
        'dd-MM-yyyy HH:mm',
      ).format(DateTime.now());

      final userIndex = _pendingUsers.indexWhere((u) => u.uid == uid);
      String? assignedMembershipId;
      if (userIndex != -1) {
        final pendingUser = _pendingUsers[userIndex];
        assignedMembershipId = pendingUser.membershipId;
        if ((assignedMembershipId == null ||
                assignedMembershipId.trim().isEmpty) &&
            pendingUser.zone != null &&
            pendingUser.zone!.isNotEmpty) {
          assignedMembershipId = await _adminRepository
              .generateNextMembershipId(pendingUser.zone!);
        }
      }

      await _adminRepository.updateUserStatus(
        uid,
        'approved',
        true,
        reviewedByName: reviewerName,
        reviewedById: reviewerId,
        reviewedAt: reviewedAtStr,
        membershipId: assignedMembershipId,
      );

      if (userIndex != -1) {
        final user = _pendingUsers[userIndex].copyWith(
          status: 'approved',
          isApproved: true,
          reviewedByName: reviewerName,
          reviewedById: reviewerId,
          reviewedAt: reviewedAtStr,
          membershipId:
              assignedMembershipId ?? _pendingUsers[userIndex].membershipId,
        );
        _pendingUsers.removeAt(userIndex);
        _approvedUsers.removeWhere((u) => u.uid == uid);
        _approvedUsers.add(user);
        _sortApprovedUsers();
      }
      _userImages.remove(uid);
      notifyListeners();
      return true;
    } catch (e) {
      _setError('Approval failed: ${e.toString()}');
      return false;
    }
  }

  /// Rejects a registration request.
  Future<bool> rejectUser(String uid) async {
    _setError(null);
    try {
      final reviewerName = _currentAdmin != null
          ? (_currentAdmin!.role == 'super_admin'
                ? 'Super Admin (${_currentAdmin!.username})'
                : '${_currentAdmin!.username} (Zonal Admin)')
          : 'Admin';
      final reviewerId = _currentAdmin?.username ?? 'admin';
      final reviewedAtStr = DateFormat(
        'dd-MM-yyyy HH:mm',
      ).format(DateTime.now());

      await _adminRepository.updateUserStatus(
        uid,
        'rejected',
        false,
        reviewedByName: reviewerName,
        reviewedById: reviewerId,
        reviewedAt: reviewedAtStr,
      );
      final userIndex = _pendingUsers.indexWhere((u) => u.uid == uid);
      if (userIndex != -1) {
        final user = _pendingUsers[userIndex].copyWith(
          status: 'rejected',
          isApproved: false,
          reviewedByName: reviewerName,
          reviewedById: reviewerId,
          reviewedAt: reviewedAtStr,
        );
        _pendingUsers.removeAt(userIndex);
        _rejectedUsers.removeWhere((u) => u.uid == uid);
        _rejectedUsers.add(user);
      }
      _userImages.remove(uid);
      notifyListeners();
      return true;
    } catch (e) {
      _setError('Rejection failed: ${e.toString()}');
      return false;
    }
  }

  /// Deletes a member permanently from database.
  Future<bool> deleteUser(String uid) async {
    _setError(null);
    try {
      // Find user details before deletion for audit trail
      final userToDelete = _pendingUsers.cast<UserModel?>().firstWhere(
            (u) => u?.uid == uid,
            orElse: () => _approvedUsers.cast<UserModel?>().firstWhere(
              (u) => u?.uid == uid,
              orElse: () => _rejectedUsers.cast<UserModel?>().firstWhere(
                (u) => u?.uid == uid,
                orElse: () => null,
              ),
            ),
          );

      await _adminRepository.deleteUser(uid);

      // Audit Log deletion
      final admin = _currentAdmin;
      await _adminRepository.logAdminAction(
        action: 'DELETE_MEMBER',
        adminUsername: admin?.username ?? 'system_admin',
        adminRole: admin?.role ?? 'admin',
        targetUid: uid,
        targetName: userToDelete?.name,
        targetMembershipId: userToDelete?.membershipId,
        details: {
          'deletedMember': userToDelete?.toJson(),
        },
      );

      _pendingUsers.removeWhere((u) => u.uid == uid);
      _approvedUsers.removeWhere((u) => u.uid == uid);
      _rejectedUsers.removeWhere((u) => u.uid == uid);
      _userImages.remove(uid);
      notifyListeners();
      return true;
    } catch (e) {
      _setError('Failed to delete user: ${e.toString()}');
      return false;
    }
  }

  /// Lazy-loads user profile image base64 on-demand.
  Future<void> fetchUserImage(String profileImageId, String userUid) async {
    if (profileImageId.startsWith('http')) return;
    if (_userImages.containsKey(userUid) ||
        _loadingImageUids.contains(userUid)) {
      return;
    }

    _loadingImageUids.add(userUid);
    notifyListeners();

    try {
      final imgData = await _adminRepository.getUserImage(profileImageId);
      if (imgData != null && imgData['imageBase64'] != null) {
        _userImages[userUid] = imgData['imageBase64'] as String;
      }
    } catch (e) {
      debugPrint('Failed to load image for $userUid: $e');
    } finally {
      _loadingImageUids.remove(userUid);
      notifyListeners();
    }
  }

  /// Fetches approved registrations from database.
  Future<void> fetchApprovedUsers() async {
    _setLoading(true);
    _setError(null);
    try {
      await _ensureAuthSession();
      _approvedUsers = await _adminRepository.getUsersByStatus('approved');
      _sortApprovedUsers();
    } catch (e) {
      _setError('Failed to fetch approved users: ${e.toString()}');
    } finally {
      _setLoading(false);
    }
  }

  int _extractSeqNum(UserModel u) {
    final id = u.membershipId;
    if (id == null || id.trim().isEmpty) return 999999;
    final match = RegExp(r'/(\d+)$').firstMatch(id.trim());
    if (match != null) {
      return int.tryParse(match.group(1)!) ?? 999999;
    }
    return 999999;
  }

  void _sortApprovedUsers() {
    _approvedUsers.sort((a, b) => _extractSeqNum(a).compareTo(_extractSeqNum(b)));
  }

  /// Fetches rejected registrations from database.
  Future<void> fetchRejectedUsers() async {
    _setLoading(true);
    _setError(null);
    try {
      await _ensureAuthSession();
      _rejectedUsers = await _adminRepository.getUsersByStatus('rejected');
    } catch (e) {
      _setError('Failed to fetch rejected users: ${e.toString()}');
    } finally {
      _setLoading(false);
    }
  }

  /// Updates user details and synchronizes the local cache/lists.
  Future<bool> updateUser(UserModel user) async {
    _setError(null);
    try {
      // Find old user details before updating for audit comparison
      final oldUser = _pendingUsers.cast<UserModel?>().firstWhere(
            (u) => u?.uid == user.uid,
            orElse: () => _approvedUsers.cast<UserModel?>().firstWhere(
              (u) => u?.uid == user.uid,
              orElse: () => _rejectedUsers.cast<UserModel?>().firstWhere(
                (u) => u?.uid == user.uid,
                orElse: () => null,
              ),
            ),
          );

      await _adminRepository.updateUser(user);

      // Audit Log for editing
      final admin = _currentAdmin;
      final changes = <String, dynamic>{};
      if (oldUser != null) {
        if (oldUser.name != user.name) changes['name'] = {'old': oldUser.name, 'new': user.name};
        if (oldUser.phoneNumber != user.phoneNumber) changes['phone'] = {'old': oldUser.phoneNumber, 'new': user.phoneNumber};
        if (oldUser.membershipId != user.membershipId) changes['membershipId'] = {'old': oldUser.membershipId, 'new': user.membershipId};
        if (oldUser.zone != user.zone) changes['zone'] = {'old': oldUser.zone, 'new': user.zone};
        if (oldUser.designation != user.designation) changes['designation'] = {'old': oldUser.designation, 'new': user.designation};
        if (oldUser.institution != user.institution) changes['institution'] = {'old': oldUser.institution, 'new': user.institution};
        if (oldUser.status != user.status) changes['status'] = {'old': oldUser.status, 'new': user.status};
      }

      await _adminRepository.logAdminAction(
        action: 'EDIT_MEMBER',
        adminUsername: admin?.username ?? 'system_admin',
        adminRole: admin?.role ?? 'admin',
        targetUid: user.uid,
        targetName: user.name,
        targetMembershipId: user.membershipId,
        details: {
          'changes': changes,
        },
      );

      // Update in pendingUsers if present
      final pendingIdx = _pendingUsers.indexWhere((u) => u.uid == user.uid);
      if (pendingIdx != -1) {
        if (user.status == 'pending') {
          _pendingUsers[pendingIdx] = user;
        } else {
          _pendingUsers.removeAt(pendingIdx);
        }
      }

      // Update in approvedUsers if present
      final approvedIdx = _approvedUsers.indexWhere((u) => u.uid == user.uid);
      if (approvedIdx != -1) {
        if (user.status == 'approved') {
          _approvedUsers[approvedIdx] = user;
          _sortApprovedUsers();
        } else {
          _approvedUsers.removeAt(approvedIdx);
        }
      }

      // Update in rejectedUsers if present
      final rejectedIdx = _rejectedUsers.indexWhere((u) => u.uid == user.uid);
      if (rejectedIdx != -1) {
        if (user.status == 'rejected') {
          _rejectedUsers[rejectedIdx] = user;
        } else {
          _rejectedUsers.removeAt(rejectedIdx);
        }
      }

      // If status changed to a new list, insert if not already present
      if (user.status == 'approved' && !_approvedUsers.any((u) => u.uid == user.uid)) {
        _approvedUsers.add(user);
        _sortApprovedUsers();
      } else if (user.status == 'pending' && !_pendingUsers.any((u) => u.uid == user.uid)) {
        _pendingUsers.add(user);
      } else if (user.status == 'rejected' && !_rejectedUsers.any((u) => u.uid == user.uid)) {
        _rejectedUsers.add(user);
      }

      notifyListeners();
      return true;
    } catch (e) {
      _setError('Failed to update user: ${e.toString()}');
      return false;
    }
  }

  /// Triggers resequencing migration (shifts 124..277 -> 49..202) and refreshes users.
  Future<Map<String, dynamic>> resequenceMembersContinuation() async {
    _setLoading(true);
    _setError(null);
    try {
      final result = await _adminRepository.resequenceMembersContinuation();
      await Future.wait([
        fetchPendingUsers(),
        fetchApprovedUsers(),
        fetchRejectedUsers(),
      ]);
      _setLoading(false);
      return result;
    } catch (e) {
      _setError('Resequencing failed: ${e.toString()}');
      _setLoading(false);
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Saves a user profile image and synchronizes local cache.
  Future<void> saveUserImage(String profileImageId, String imageBase64, String userUid) async {
    await _adminRepository.saveUserImage(profileImageId, imageBase64);
    _userImages[userUid] = imageBase64;
    notifyListeners();
  }

  /// Explicitly adds or updates a member's role in the State Committee, Executive Committee, or Zonal Committee.
  Future<bool> addMemberToCommittee({
    required String uid,
    bool? isState,
    CommitteeType? type,
    required String role,
    String? zone,
  }) async {
    final userIdx = _approvedUsers.indexWhere((u) => u.uid == uid);
    if (userIdx == -1) return false;

    final user = _approvedUsers[userIdx];
    final effectiveType =
        type ??
        (isState == true ? CommitteeType.state : CommitteeType.executive);

    UserModel updatedUser;
    switch (effectiveType) {
      case CommitteeType.state:
        updatedUser = user.copyWith(stateCommitteeRole: role);
        break;
      case CommitteeType.executive:
        updatedUser = user.copyWith(executiveCommitteeRole: role);
        break;
      case CommitteeType.zonal:
        updatedUser = user.copyWith(
          zonalCommitteeRole: role,
          zone: (zone != null && zone.isNotEmpty) ? zone : user.zone,
        );
        break;
    }

    return await updateUser(updatedUser);
  }

  /// Removes a member from the State Committee, Executive Committee, or Zonal Committee.
  Future<bool> removeMemberFromCommittee({
    required String uid,
    bool? isState,
    CommitteeType? type,
  }) async {
    final userIdx = _approvedUsers.indexWhere((u) => u.uid == uid);
    if (userIdx == -1) return false;

    final user = _approvedUsers[userIdx];
    final effectiveType =
        type ??
        (isState == true ? CommitteeType.state : CommitteeType.executive);

    String? newDesignation = user.designation;
    UserModel updatedUser;

    switch (effectiveType) {
      case CommitteeType.state:
        if (user.designation?.trim().toLowerCase() ==
            'state committee member') {
          newDesignation = 'Member';
        }
        updatedUser = user.copyWith(
          designation: newDesignation,
          clearStateCommitteeRole: true,
        );
        break;
      case CommitteeType.executive:
        if (user.designation?.trim().toLowerCase() ==
                'executive committee member' ||
            user.designation?.trim().toLowerCase() ==
                'executive commitee member') {
          newDesignation = 'Member';
        }
        updatedUser = user.copyWith(
          designation: newDesignation,
          clearExecutiveCommitteeRole: true,
        );
        break;
      case CommitteeType.zonal:
        if (user.designation?.trim().toLowerCase() ==
                'zonal committee member' ||
            user.designation?.trim().toLowerCase() == 'zonal commitee member') {
          newDesignation = 'Member';
        }
        updatedUser = user.copyWith(
          designation: newDesignation,
          clearZonalCommitteeRole: true,
        );
        break;
    }

    return await updateUser(updatedUser);
  }

  /// Adds multiple members to a committee in batch.
  Future<int> addMembersToCommitteeBatch({
    required List<String> uids,
    CommitteeType? type,
    bool? isState,
    required String defaultRole,
    String? zone,
  }) async {
    if (uids.isEmpty) return 0;
    _setLoading(true);
    _setError(null);
    try {
      final effectiveType =
          type ??
          (isState == true ? CommitteeType.state : CommitteeType.executive);

      final List<UserModel> usersToUpdate = [];
      for (final uid in uids) {
        final idx = _approvedUsers.indexWhere((u) => u.uid == uid);
        if (idx == -1) continue;
        final user = _approvedUsers[idx];

        String roleToSave;
        if (effectiveType == CommitteeType.zonal) {
          if (user.zonalCommitteeRole != null &&
              user.zonalCommitteeRole!.trim().isNotEmpty) {
            roleToSave = user.zonalCommitteeRole!.trim();
          } else if (user.designation != null &&
              user.designation!.trim().isNotEmpty) {
            roleToSave = user.designation!.trim();
          } else {
            roleToSave = defaultRole;
          }
        } else if (effectiveType == CommitteeType.state) {
          if (user.stateCommitteeRole != null &&
              user.stateCommitteeRole!.trim().isNotEmpty) {
            roleToSave = user.stateCommitteeRole!.trim();
          } else if (user.designation != null &&
              user.designation!.trim().isNotEmpty) {
            roleToSave = user.designation!.trim();
          } else {
            roleToSave = defaultRole;
          }
        } else {
          if (user.executiveCommitteeRole != null &&
              user.executiveCommitteeRole!.trim().isNotEmpty) {
            roleToSave = user.executiveCommitteeRole!.trim();
          } else if (user.designation != null &&
              user.designation!.trim().isNotEmpty) {
            roleToSave = user.designation!.trim();
          } else {
            roleToSave = defaultRole;
          }
        }

        final targetZone = (user.zone != null && user.zone!.trim().isNotEmpty)
            ? user.zone
            : (zone != null && zone != 'All' ? zone : null);

        UserModel updatedUser;
        switch (effectiveType) {
          case CommitteeType.state:
            updatedUser = user.copyWith(stateCommitteeRole: roleToSave);
            break;
          case CommitteeType.executive:
            updatedUser = user.copyWith(executiveCommitteeRole: roleToSave);
            break;
          case CommitteeType.zonal:
            updatedUser = user.copyWith(
              zonalCommitteeRole: roleToSave,
              zone: targetZone,
            );
            break;
        }
        usersToUpdate.add(updatedUser);
      }

      if (usersToUpdate.isEmpty) return 0;

      await _adminRepository.saveUsersBatch(usersToUpdate);

      // Update local cache
      for (final updated in usersToUpdate) {
        final idx = _approvedUsers.indexWhere((u) => u.uid == updated.uid);
        if (idx != -1) {
          _approvedUsers[idx] = updated;
        }
      }
      _sortApprovedUsers();
      notifyListeners();
      return usersToUpdate.length;
    } catch (e) {
      _setError('Failed to batch add members to committee: ${e.toString()}');
      return 0;
    } finally {
      _setLoading(false);
    }
  }

  // ==========================================
  // Admin & Zones Operations
  // ==========================================

  Future<void> fetchAdmins() async {
    _setLoading(true);
    try {
      _admins = await _adminRepository.getAdmins();
    } catch (e) {
      _setError('Failed to fetch admins: ${e.toString()}');
    } finally {
      _setLoading(false);
    }
  }

  Future<void> fetchZones() async {
    _setLoading(true);
    try {
      final fetched = await _adminRepository.getZones();
      _zones = fetched;
    } catch (e) {
      _setError('Failed to fetch zones: ${e.toString()}');
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> addAdmin(AdminModel admin) async {
    _setError(null);
    try {
      await _adminRepository.saveAdmin(admin);
      await fetchAdmins();
      return true;
    } catch (e) {
      _setError('Failed to add admin: ${e.toString()}');
      return false;
    }
  }

  Future<bool> deleteAdmin(String username) async {
    _setError(null);
    try {
      await _adminRepository.deleteAdmin(username);
      await fetchAdmins();
      return true;
    } catch (e) {
      _setError('Failed to delete admin: ${e.toString()}');
      return false;
    }
  }

  Future<bool> addZone(String name) async {
    _setError(null);
    try {
      await _adminRepository.saveZone(name);
      await fetchZones();
      return true;
    } catch (e) {
      _setError('Failed to add zone: ${e.toString()}');
      return false;
    }
  }

  Future<bool> deleteZone(String name) async {
    _setError(null);
    try {
      await _adminRepository.deleteZone(name);
      await fetchZones();
      return true;
    } catch (e) {
      _setError('Failed to delete zone: ${e.toString()}');
      return false;
    }
  }

  Future<void> fetchDesignations() async {
    _setLoading(true);
    try {
      _designations = await _adminRepository.getDesignations();
    } catch (e) {
      _setError('Failed to fetch designations: ${e.toString()}');
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> addDesignation(String name) async {
    _setError(null);
    try {
      await _adminRepository.saveDesignation(name);
      await fetchDesignations();
      return true;
    } catch (e) {
      _setError('Failed to add designation: ${e.toString()}');
      return false;
    }
  }

  Future<bool> deleteDesignation(String name) async {
    _setError(null);
    try {
      await _adminRepository.deleteDesignation(name);
      await fetchDesignations();
      return true;
    } catch (e) {
      _setError('Failed to delete designation: ${e.toString()}');
      return false;
    }
  }
}
