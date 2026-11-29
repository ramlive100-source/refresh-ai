import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:refresh_ai_flutter/app/app_providers.dart';
import 'package:refresh_ai_flutter/core/network/api_client.dart';
import 'package:refresh_ai_flutter/features/auth/auth_models.dart';
import 'package:refresh_ai_flutter/features/devices/device_models.dart';

class DevicesState {
  const DevicesState({
    this.items = const <RegisteredDeviceModel>[],
    this.adminItems = const <AdminDeviceModel>[],
    this.auditLogs = const <DeviceAuditEntry>[],
    this.capacity,
    this.loading = false,
    this.busy = false,
    this.errorMessage,
    this.infoMessage,
  });

  final List<RegisteredDeviceModel> items;
  final List<AdminDeviceModel> adminItems;
  final List<DeviceAuditEntry> auditLogs;
  final DeviceCapacitySummary? capacity;
  final bool loading;
  final bool busy;
  final String? errorMessage;
  final String? infoMessage;

  DevicesState copyWith({
    List<RegisteredDeviceModel>? items,
    List<AdminDeviceModel>? adminItems,
    List<DeviceAuditEntry>? auditLogs,
    DeviceCapacitySummary? capacity,
    bool? loading,
    bool? busy,
    String? errorMessage,
    String? infoMessage,
    bool clearError = false,
    bool clearInfo = false,
  }) =>
      DevicesState(
        items: items ?? this.items,
        adminItems: adminItems ?? this.adminItems,
        auditLogs: auditLogs ?? this.auditLogs,
        capacity: capacity ?? this.capacity,
        loading: loading ?? this.loading,
        busy: busy ?? this.busy,
        errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
        infoMessage: clearInfo ? null : (infoMessage ?? this.infoMessage),
      );
}

class DevicesController extends Notifier<DevicesState> {
  @override
  DevicesState build() {
    final auth = ref.watch(authControllerProvider);
    if (auth.status == AuthStatus.authenticated ||
        auth.status == AuthStatus.deviceBlocked) {
      Future.microtask(refreshAll);
    }
    return const DevicesState();
  }

  Future<void> refreshAll() async {
    final auth = ref.read(authControllerProvider);
    if (auth.user == null) return;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final repo = ref.read(deviceRepositoryProvider);
      final installId =
          await ref.read(deviceIdStoreProvider).getOrCreateInstallId();
      final mine = await repo.listMyDevices(currentInstallId: installId);
      List<AdminDeviceModel> adminList = const <AdminDeviceModel>[];
      List<DeviceAuditEntry> audits = const <DeviceAuditEntry>[];
      DeviceCapacitySummary cap = mine.capacity;
      if (auth.user!.isAdmin) {
        final adminRes = await repo.adminListDevices();
        adminList = adminRes.items;
        cap = adminRes.capacity;
        audits = await repo.adminListAuditLogs();
      }
      state = state.copyWith(
        loading: false,
        items: mine.items,
        adminItems: adminList,
        auditLogs: audits,
        capacity: cap,
      );
    } on ApiException catch (err) {
      state = state.copyWith(loading: false, errorMessage: err.message);
    } catch (err) {
      state = state.copyWith(loading: false, errorMessage: err.toString());
    }
  }

  Future<bool> revokeOwnDevice(RegisteredDeviceModel device) async {
    state = state.copyWith(busy: true, clearError: true, clearInfo: true);
    try {
      await ref.read(deviceRepositoryProvider).revokeOwnDevice(device.id);
      if (device.isCurrent) {
        await ref.read(deviceIdStoreProvider).setRegisteredDeviceId(null);
      }
      await refreshAll();
      if (device.isCurrent) {
        ref.read(authControllerProvider.notifier).handleDeviceBlocked(
              'DEVICE_REVOKED',
              'This device was revoked. Sign out or re-enroll if a slot is available.',
            );
      } else {
        state = state.copyWith(
          busy: false,
          infoMessage: 'Device revoked and slot freed.',
        );
      }
      return true;
    } on ApiException catch (err) {
      state = state.copyWith(busy: false, errorMessage: err.message);
      return false;
    } catch (err) {
      state = state.copyWith(busy: false, errorMessage: err.toString());
      return false;
    }
  }

  Future<bool> adminRevokeDevice(
    AdminDeviceModel device, {
    bool block = false,
  }) async {
    state = state.copyWith(busy: true, clearError: true, clearInfo: true);
    try {
      await ref.read(deviceRepositoryProvider).adminRevokeDevice(
            device.id,
            block: block,
            reason: block
                ? 'Blocked by administrator.'
                : 'Revoked by administrator.',
          );
      await refreshAll();
      state = state.copyWith(
        busy: false,
        infoMessage: block
            ? 'Device blocked and slot freed.'
            : 'Device revoked and slot freed.',
      );
      return true;
    } on ApiException catch (err) {
      state = state.copyWith(busy: false, errorMessage: err.message);
      return false;
    } catch (err) {
      state = state.copyWith(busy: false, errorMessage: err.toString());
      return false;
    }
  }
}

