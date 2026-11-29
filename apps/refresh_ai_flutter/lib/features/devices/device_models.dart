class DeviceCapacitySummary {
  const DeviceCapacitySummary({
    required this.activeDevices,
    required this.maxDevices,
    required this.availableSlots,
  });

  final int activeDevices;
  final int maxDevices;
  final int availableSlots;

  factory DeviceCapacitySummary.fromJson(Map<String, dynamic> json) =>
      DeviceCapacitySummary(
        activeDevices: (json['active_devices'] as num?)?.toInt() ?? 0,
        maxDevices: (json['max_devices'] as num?)?.toInt() ?? 20,
        availableSlots: (json['available_slots'] as num?)?.toInt() ?? 0,
      );
}

class RegisteredDeviceModel {
  const RegisteredDeviceModel({
    required this.id,
    this.displayName,
    required this.platform,
    this.appVersion,
    required this.status,
    this.slotNumber,
    required this.createdAt,
    required this.lastSeenAt,
    this.revokedAt,
    this.revocationReason,
    this.isCurrent = false,
  });

  final String id;
  final String? displayName;
  final String platform;
  final String? appVersion;
  final String status;
  final int? slotNumber;
  final DateTime createdAt;
  final DateTime lastSeenAt;
  final DateTime? revokedAt;
  final String? revocationReason;
  final bool isCurrent;

  bool get isActive => status == 'active';

  factory RegisteredDeviceModel.fromJson(Map<String, dynamic> json) =>
      RegisteredDeviceModel(
        id: (json['id'] as String?) ?? '',
        displayName: json['display_name'] as String?,
        platform: (json['platform'] as String?) ?? 'android',
        appVersion: json['app_version'] as String?,
        status: (json['status'] as String?) ?? 'active',
        slotNumber: (json['slot_number'] as num?)?.toInt(),
        createdAt: DateTime.tryParse((json['created_at'] as String?) ?? '') ??
            DateTime.now(),
        lastSeenAt: DateTime.tryParse((json['last_seen_at'] as String?) ?? '') ??
            DateTime.now(),
        revokedAt: json['revoked_at'] != null
            ? DateTime.tryParse(json['revoked_at'] as String)
            : null,
        revocationReason: json['revocation_reason'] as String?,
        isCurrent: (json['is_current'] as bool?) ?? false,
      );
}

class DeviceEnrollResult {
  const DeviceEnrollResult({
    required this.device,
    required this.capacity,
    required this.alreadyRegistered,
  });

  final RegisteredDeviceModel device;
  final DeviceCapacitySummary capacity;
  final bool alreadyRegistered;

  factory DeviceEnrollResult.fromJson(Map<String, dynamic> json) =>
      DeviceEnrollResult(
        device: RegisteredDeviceModel.fromJson(
          (json['device'] as Map<String, dynamic>?) ?? <String, dynamic>{},
        ),
        capacity: DeviceCapacitySummary.fromJson(
          (json['capacity'] as Map<String, dynamic>?) ?? <String, dynamic>{},
        ),
        alreadyRegistered: (json['already_registered'] as bool?) ?? false,
      );
}

class AdminDeviceModel {
  const AdminDeviceModel({
    required this.id,
    required this.firebaseUid,
    this.userEmail,
    this.userDisplayName,
    this.displayName,
    required this.platform,
    this.appVersion,
    required this.status,
    this.slotNumber,
    required this.createdAt,
    required this.lastSeenAt,
    this.revokedByUid,
    this.revocationReason,
  });

  final String id;
  final String firebaseUid;
  final String? userEmail;
  final String? userDisplayName;
  final String? displayName;
  final String platform;
  final String? appVersion;
  final String status;
  final int? slotNumber;
  final DateTime createdAt;
  final DateTime lastSeenAt;
  final String? revokedByUid;
  final String? revocationReason;

  bool get isActive => status == 'active';

  factory AdminDeviceModel.fromJson(Map<String, dynamic> json) =>
      AdminDeviceModel(
        id: (json['id'] as String?) ?? '',
        firebaseUid: (json['firebase_uid'] as String?) ?? '',
        userEmail: json['user_email'] as String?,
        userDisplayName: json['user_display_name'] as String?,
        displayName: json['display_name'] as String?,
        platform: (json['platform'] as String?) ?? 'android',
        appVersion: json['app_version'] as String?,
        status: (json['status'] as String?) ?? 'active',
        slotNumber: (json['slot_number'] as num?)?.toInt(),
        createdAt: DateTime.tryParse((json['created_at'] as String?) ?? '') ??
            DateTime.now(),
        lastSeenAt: DateTime.tryParse((json['last_seen_at'] as String?) ?? '') ??
            DateTime.now(),
        revokedByUid: json['revoked_by_uid'] as String?,
        revocationReason: json['revocation_reason'] as String?,
      );
}

class DeviceAuditEntry {
  const DeviceAuditEntry({
    required this.id,
    required this.actorFirebaseUid,
    this.targetFirebaseUid,
    required this.action,
    required this.createdAt,
  });

  final String id;
  final String actorFirebaseUid;
  final String? targetFirebaseUid;
  final String action;
  final DateTime createdAt;

  factory DeviceAuditEntry.fromJson(Map<String, dynamic> json) =>
      DeviceAuditEntry(
        id: (json['id'] as String?) ?? '',
        actorFirebaseUid: (json['actor_firebase_uid'] as String?) ?? '',
        targetFirebaseUid: json['target_firebase_uid'] as String?,
        action: (json['action'] as String?) ?? '',
        createdAt: DateTime.tryParse((json['created_at'] as String?) ?? '') ??
            DateTime.now(),
      );
}

