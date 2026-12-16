/// UserModel represents a registered user in the My KGRA application.
/// 
/// It encapsulates registration details and authorization flags.
class UserModel {
  final String uid;
  final String name;
  final String phoneNumber;
  final String? designation;
  final String? institution;
  final String? profileImageId;
  final bool isApproved;
  final String status; // e.g. 'pending', 'approved', 'rejected'
  final DateTime createdAt;
  
  // Updated fields
  final String? zone;
  final String? dateOfBirth;
  final String? dateOfJoin;
  final String? membershipId;
  final String? dateOfRetirement;
  final String? reviewedByName;
  final String? reviewedById;
  final String? reviewedAt;
  final List<String>? designations;
  final String? stateCommitteeRole;
  final String? executiveCommitteeRole;
  final String? zonalCommitteeRole;
  final bool isMemberPaid;
  final List<String> paidYears;
  final String? lastPaidYear;
  final Map<String, dynamic> yearlyPayments;

  const UserModel({
    required this.uid,
    required this.name,
    required this.phoneNumber,
    this.designation,
    this.designations,
    this.stateCommitteeRole,
    this.executiveCommitteeRole,
    this.zonalCommitteeRole,
    this.institution,
    this.profileImageId,
    this.isApproved = false,
    this.status = 'pending',
    required this.createdAt,
    this.zone,
    this.dateOfBirth,
    this.dateOfJoin,
    this.membershipId,
    this.dateOfRetirement,
    this.reviewedByName,
    this.reviewedById,
    this.reviewedAt,
    this.isMemberPaid = false,
    this.paidYears = const [],
    this.lastPaidYear,
    this.yearlyPayments = const {},
  });

  /// Returns true if the user has an approved/verified payment recorded for [year].
  bool hasPaidForYear(String year) {
    if (year.trim().isEmpty) return false;
    final key = year.trim();
    final yearEntry = yearlyPayments[key];
    if (yearEntry is Map) {
      final status = yearEntry['status']?.toString().toUpperCase() ?? '';
      if (status == 'REJECTED' || status == 'PENDING' || status == 'SUBMITTED') {
        return false;
      }
      if (status == 'APPROVED' || status == 'VERIFIED' || status == 'SUCCESS') {
        return true;
      }
    }
    return paidYears.contains(key);
  }

  /// Returns true if the user's payment proof for [year] is awaiting admin approval.
  bool isPaymentPendingForYear(String year) {
    if (year.trim().isEmpty) return false;
    final key = year.trim();
    final yearEntry = yearlyPayments[key];
    if (yearEntry is Map) {
      final status = yearEntry['status']?.toString().toUpperCase() ?? '';
      return status == 'PENDING' || status == 'SUBMITTED';
    }
    return false;
  }

  /// Returns a normalized list of all unique designations the user holds,
  /// taking both [designations] and comma-separated [designation] into account.
  List<String> get allDesignations {
    final list = <String>[];
    if (designations != null && designations!.isNotEmpty) {
      for (final d in designations!) {
        final trimmed = d.trim();
        if (trimmed.isNotEmpty && !list.any((x) => x.toLowerCase() == trimmed.toLowerCase())) {
          list.add(trimmed);
        }
      }
    }
    if (designation != null && designation!.trim().isNotEmpty) {
      for (final part in designation!.split(',')) {
        final trimmed = part.trim();
        if (trimmed.isNotEmpty && !list.any((x) => x.toLowerCase() == trimmed.toLowerCase())) {
          list.add(trimmed);
        }
      }
    }
    return list;
  }

  /// Creates a copy of the UserModel with replaced fields.
  UserModel copyWith({
    String? uid,
    String? name,
    String? phoneNumber,
    String? designation,
    List<String>? designations,
    String? institution,
    String? profileImageId,
    bool? isApproved,
    String? status,
    DateTime? createdAt,
    String? zone,
    String? dateOfBirth,
    String? dateOfJoin,
    String? membershipId,
    String? dateOfRetirement,
    String? reviewedByName,
    String? reviewedById,
    String? reviewedAt,
    String? stateCommitteeRole,
    String? executiveCommitteeRole,
    String? zonalCommitteeRole,
    bool? isMemberPaid,
    List<String>? paidYears,
    String? lastPaidYear,
    Map<String, dynamic>? yearlyPayments,
    bool clearStateCommitteeRole = false,
    bool clearExecutiveCommitteeRole = false,
    bool clearZonalCommitteeRole = false,
  }) {
    return UserModel(
      uid: uid ?? this.uid,
      name: name ?? this.name,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      designation: designation ?? this.designation,
      designations: designations ?? this.designations,
      stateCommitteeRole: clearStateCommitteeRole ? null : (stateCommitteeRole ?? this.stateCommitteeRole),
      executiveCommitteeRole: clearExecutiveCommitteeRole ? null : (executiveCommitteeRole ?? this.executiveCommitteeRole),
      zonalCommitteeRole: clearZonalCommitteeRole ? null : (zonalCommitteeRole ?? this.zonalCommitteeRole),
      institution: institution ?? this.institution,
      profileImageId: profileImageId ?? this.profileImageId,
      isApproved: isApproved ?? this.isApproved,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      zone: zone ?? this.zone,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      dateOfJoin: dateOfJoin ?? this.dateOfJoin,
      membershipId: membershipId ?? this.membershipId,
      dateOfRetirement: dateOfRetirement ?? this.dateOfRetirement,
      reviewedByName: reviewedByName ?? this.reviewedByName,
      reviewedById: reviewedById ?? this.reviewedById,
      reviewedAt: reviewedAt ?? this.reviewedAt,
      isMemberPaid: isMemberPaid ?? this.isMemberPaid,
      paidYears: paidYears ?? this.paidYears,
      lastPaidYear: lastPaidYear ?? this.lastPaidYear,
      yearlyPayments: yearlyPayments ?? this.yearlyPayments,
    );
  }

  /// Creates a UserModel instance from a JSON map.
  factory UserModel.fromJson(Map<String, dynamic> json, {String? docId}) {
    DateTime parsedDate;
    final rawCreatedAt = json['createdAt'];
    if (rawCreatedAt == null) {
      parsedDate = DateTime.now();
    } else if (rawCreatedAt is String) {
      parsedDate = DateTime.tryParse(rawCreatedAt) ?? DateTime.now();
    } else {
      // Handle Firestore Timestamp dynamically
      try {
        parsedDate = (rawCreatedAt as dynamic).toDate() as DateTime;
      } catch (_) {
        parsedDate = DateTime.now();
      }
    }

    final rawUid = json['uid']?.toString() ?? '';
    final effectiveUid = rawUid.isNotEmpty ? rawUid : (docId ?? '');

    List<String>? parsedDesignations;
    if (json['designations'] is List) {
      parsedDesignations = (json['designations'] as List)
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }

    final parsedPaidYears = (json['paidYears'] is List)
        ? (json['paidYears'] as List)
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : const <String>[];

    final parsedYearlyPayments = (json['yearlyPayments'] is Map)
        ? Map<String, dynamic>.from(
            _sanitizeJsonValue(json['yearlyPayments']) as Map,
          )
        : const <String, dynamic>{};

    return UserModel(
      uid: effectiveUid,
      name: json['name'] as String? ?? '',
      phoneNumber: json['phoneNumber'] as String? ?? '',
      designation: json['designation'] as String?,
      designations: parsedDesignations,
      stateCommitteeRole: json['stateCommitteeRole'] as String?,
      executiveCommitteeRole: json['executiveCommitteeRole'] as String?,
      zonalCommitteeRole: json['zonalCommitteeRole'] as String?,
      institution: json['institution'] as String?,
      profileImageId: json['profileImageId'] as String?,
      isApproved: json['isApproved'] as bool? ?? false,
      status: json['status'] as String? ?? 'pending',
      createdAt: parsedDate,
      zone: json['zone'] as String?,
      dateOfBirth: json['dateOfBirth'] as String?,
      dateOfJoin: json['dateOfJoin'] as String?,
      membershipId: json['membershipId'] as String?,
      dateOfRetirement: json['dateOfRetirement'] as String?,
      reviewedByName: json['reviewedByName'] as String?,
      reviewedById: json['reviewedById'] as String?,
      reviewedAt: json['reviewedAt'] as String?,
      isMemberPaid: json['isMemberPaid'] as bool? ?? false,
      paidYears: parsedPaidYears,
      lastPaidYear: json['lastPaidYear'] as String?,
      yearlyPayments: parsedYearlyPayments,
    );
  }

  /// Converts the UserModel instance into a JSON map.
  Map<String, dynamic> toJson() {
    final effectiveDesignations = designations ??
        (designation != null && designation!.isNotEmpty
            ? designation!.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList()
            : null);

    return {
      'uid': uid,
      'name': name,
      'phoneNumber': phoneNumber,
      'designation': designation,
      'designations': effectiveDesignations,
      'stateCommitteeRole': stateCommitteeRole,
      'executiveCommitteeRole': executiveCommitteeRole,
      'zonalCommitteeRole': zonalCommitteeRole,
      'institution': institution,
      'profileImageId': profileImageId,
      'isApproved': isApproved,
      'status': status,
      'createdAt': createdAt.toIso8601String(),
      'zone': zone,
      'dateOfBirth': dateOfBirth,
      'dateOfJoin': dateOfJoin,
      'membershipId': membershipId,
      'dateOfRetirement': dateOfRetirement,
      'reviewedByName': reviewedByName,
      'reviewedById': reviewedById,
      'reviewedAt': reviewedAt,
      'isMemberPaid': isMemberPaid,
      'paidYears': paidYears,
      'lastPaidYear': lastPaidYear,
      'yearlyPayments': _sanitizeJsonValue(yearlyPayments),
    };
  }

  static dynamic _sanitizeJsonValue(dynamic value) {
    if (value == null || value is num || value is String || value is bool) {
      return value;
    }
    if (value is DateTime) {
      return value.toIso8601String();
    }
    if (value is Map) {
      return value.map(
        (k, v) => MapEntry(k.toString(), _sanitizeJsonValue(v)),
      );
    }
    if (value is List) {
      return value.map(_sanitizeJsonValue).toList();
    }
    // Handle Firestore Timestamp without importing cloud_firestore directly
    try {
      final dt = (value as dynamic).toDate() as DateTime;
      return dt.toIso8601String();
    } catch (_) {
      return value.toString();
    }
  }

  @override
  String toString() {
    return 'UserModel(uid: $uid, name: $name, phoneNumber: $phoneNumber, designation: $designation, institution: $institution, profileImageId: $profileImageId, isApproved: $isApproved, status: $status, createdAt: $createdAt, zone: $zone, dateOfBirth: $dateOfBirth, dateOfJoin: $dateOfJoin, membershipId: $membershipId, dateOfRetirement: $dateOfRetirement, reviewedByName: $reviewedByName, reviewedById: $reviewedById, reviewedAt: $reviewedAt)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
  
    return other is UserModel &&
      other.uid == uid &&
      other.name == name &&
      other.phoneNumber == phoneNumber &&
      other.designation == designation &&
      other.institution == institution &&
      other.profileImageId == profileImageId &&
      other.isApproved == isApproved &&
      other.status == status &&
      other.createdAt == createdAt &&
      other.zone == zone &&
      other.dateOfBirth == dateOfBirth &&
      other.dateOfJoin == dateOfJoin &&
      other.membershipId == membershipId &&
      other.dateOfRetirement == dateOfRetirement &&
      other.reviewedByName == reviewedByName &&
      other.reviewedById == reviewedById &&
      other.reviewedAt == reviewedAt;
  }

  @override
  int get hashCode {
    return uid.hashCode ^
      name.hashCode ^
      phoneNumber.hashCode ^
      designation.hashCode ^
      institution.hashCode ^
      profileImageId.hashCode ^
      isApproved.hashCode ^
      status.hashCode ^
      createdAt.hashCode ^
      zone.hashCode ^
      dateOfBirth.hashCode ^
      dateOfJoin.hashCode ^
      membershipId.hashCode ^
      dateOfRetirement.hashCode ^
      reviewedByName.hashCode ^
      reviewedById.hashCode ^
      reviewedAt.hashCode;
  }
}
