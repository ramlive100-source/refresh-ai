import 'package:refresh_ai_flutter/core/network/api_client.dart';
import 'package:refresh_ai_flutter/features/devices/device_models.dart';

class DevicePageResult {
  const DevicePageResult({required this.items, required this.capacity});

  final List<RegisteredDeviceModel> items;
  final DeviceCapacitySummary capacity;
}

class AdminDevicePageResult {
  const AdminDevicePageResult({required this.items, required this.capacity});

  final List<AdminDeviceModel> items;
  final DeviceCapacitySummary capacity;
}

class DeviceRepository {
  const DeviceRepository(this._api);

  final ApiClient _api;

  Future<DeviceEnrollResult> enrollDevice({
    required String installationId,
    String displayName = 'Android Phone',
    String platform = 'android',
    String appVersion = '1.0.0',
  }) async {
    final decoded = await _api.postJson(
      '/api/v1/devices/enroll',
      idempotent: true,
      body: <String, dynamic>{
        'installation_id': installationId,
        'display_name': displayName,
        'platform': platform,
        'app_version': appVersion,
      },
    );
    return DeviceEnrollResult.fromJson(decoded as Map<String, dynamic>);
  }

  Future<DevicePageResult> listMyDevices({String? currentInstallId}) async {
    final decoded = await _api.getJson(
      '/api/v1/devices',
      query: <String, String>{
        if (currentInstallId != null && currentInstallId.isNotEmpty)
          'current_install_id': currentInstallId,
      },
    ) as Map<String, dynamic>;
    final raw = (decoded['items'] as List<dynamic>?) ?? <dynamic>[];
    return DevicePageResult(
      items: raw
          .map((e) => RegisteredDeviceModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      capacity: DeviceCapacitySummary.fromJson(
        (decoded['capacity'] as Map<String, dynamic>?) ?? <String, dynamic>{},
      ),
    );
  }

  Future<RegisteredDeviceModel> revokeOwnDevice(String deviceId) async {
    final decoded = await _api.deleteJson('/api/v1/devices/$deviceId');
    return RegisteredDeviceModel.fromJson(decoded as Map<String, dynamic>);
  }

  Future<AdminDevicePageResult> adminListDevices() async {
    final decoded =
        await _api.getJson('/api/v1/admin/devices') as Map<String, dynamic>;
    final raw = (decoded['items'] as List<dynamic>?) ?? <dynamic>[];
    return AdminDevicePageResult(
      items: raw
          .map((e) => AdminDeviceModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      capacity: DeviceCapacitySummary.fromJson(
        (decoded['capacity'] as Map<String, dynamic>?) ?? <String, dynamic>{},
      ),
    );
  }

  Future<List<DeviceAuditEntry>> adminListAuditLogs() async {
    final decoded =
        await _api.getJson('/api/v1/admin/devices/audit') as Map<String, dynamic>;
    final raw = (decoded['items'] as List<dynamic>?) ?? <dynamic>[];
    return raw
        .map((e) => DeviceAuditEntry.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> adminRevokeDevice(
    String deviceId, {
    bool block = false,
    String? reason,
  }) async {
    await _api.postJson(
      '/api/v1/admin/devices/$deviceId/revoke',
      body: <String, dynamic>{
        'block': block,
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      },
    );
  }
}

