import '../../../../core/services/firestore_service.dart';
import '../../../auth/data/models/user_model.dart';
import '../../../auth/data/models/admin_model.dart';

/// AdminRepository orchestrates data transactions for administrative tasks.
class AdminRepository {
  final FirestoreService _firestoreService;

  AdminRepository({required FirestoreService firestoreService})
      : _firestoreService = firestoreService;

  /// Retrieves list of all pending users.
  Future<List<UserModel>> getPendingUsers() async {
    return await _firestoreService.getPendingUsers();
  }

  /// Updates status and approval status for user.
  Future<void> updateUserStatus(
    String uid, 
    String status, 
    bool isApproved, {
    String? reviewedByName,
    String? reviewedById,
    String? reviewedAt,
    String? membershipId,
  }) async {
    await _firestoreService.updateUserStatus(
      uid, 
      status, 
      isApproved,
      reviewedByName: reviewedByName,
      reviewedById: reviewedById,
      reviewedAt: reviewedAt,
      membershipId: membershipId,
    );
  }

  /// Retrieves user image details by profileImageId.
  Future<Map<String, dynamic>?> getUserImage(String profileImageId) async {
    return await _firestoreService.getUserImage(profileImageId);
  }

  /// Retrieves list of users by status.
  Future<List<UserModel>> getUsersByStatus(String status) async {
    return await _firestoreService.getUsersByStatus(status);
  }

  /// Deletes a user document completely by UID.
  Future<void> deleteUser(String uid) async {
    await _firestoreService.deleteUser(uid);
  }

  /// Logs administrative action into Firestore ADMIN_LOGS.
  Future<void> logAdminAction({
    required String action,
    required String adminUsername,
    required String adminRole,
    required String targetUid,
    String? targetName,
    String? targetMembershipId,
    Map<String, dynamic>? details,
  }) async {
    await _firestoreService.logAdminAction(
      action: action,
      adminUsername: adminUsername,
      adminRole: adminRole,
      targetUid: targetUid,
      targetName: targetName,
      targetMembershipId: targetMembershipId,
      details: details,
    );
  }

  /// Updates a user's details completely in Firestore.
  Future<void> updateUser(UserModel user) async {
    await _firestoreService.saveUser(user);
  }

  /// Saves multiple users in batch in Firestore.
  Future<void> saveUsersBatch(List<UserModel> users) async {
    await _firestoreService.saveUsersBatch(users);
  }

  /// Resequences members (124 -> 49, etc.) to restore sequential continuation.
  Future<Map<String, dynamic>> resequenceMembersContinuation() async {
    return await _firestoreService.resequenceMembersContinuation();
  }

  /// Saves or updates a user profile image document in Firestore.
  Future<void> saveUserImage(String profileImageId, String imageBase64) async {
    await _firestoreService.saveUserImage(profileImageId, imageBase64);
  }

  // ==========================================
  // Admin & Zones Management
  // ==========================================

  Future<AdminModel?> getAdminByUsername(String username) async {
    return await _firestoreService.getAdminByUsername(username);
  }

  Future<void> saveAdmin(AdminModel admin) async {
    await _firestoreService.saveAdmin(admin);
  }

  Future<List<AdminModel>> getAdmins() async {
    return await _firestoreService.getAdmins();
  }

  Future<void> deleteAdmin(String username) async {
    await _firestoreService.deleteAdmin(username);
  }

  Future<List<String>> getZones() async {
    return await _firestoreService.getZones();
  }

  Future<void> saveZone(String name) async {
    await _firestoreService.saveZone(name);
  }

  Future<void> deleteZone(String name) async {
    await _firestoreService.deleteZone(name);
  }

  Future<List<String>> getDesignations() async {
    return await _firestoreService.getDesignations();
  }

  Future<void> saveDesignation(String name) async {
    await _firestoreService.saveDesignation(name);
  }

  Future<void> deleteDesignation(String name) async {
    await _firestoreService.deleteDesignation(name);
  }

  Future<String> generateNextMembershipId(String zone) async {
    return await _firestoreService.generateNextMembershipId(zone);
  }
}
