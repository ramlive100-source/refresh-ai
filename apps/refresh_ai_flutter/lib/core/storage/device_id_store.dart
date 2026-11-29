import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract class DeviceIdStore {
  Future<String> getOrCreateInstallId();
  Future<String?> getRegisteredDeviceId();
  Future<void> setRegisteredDeviceId(String? deviceId);
}

String generateSecureInstallUuid() {
  final rng = Random.secure();
  final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  String hex(int v) => v.toRadixString(16).padLeft(2, '0');
  final b = bytes.map(hex).join();
  return '${b.substring(0, 8)}-${b.substring(8, 12)}-${b.substring(12, 16)}-${b.substring(16, 20)}-${b.substring(20, 32)}';
}

class FlutterSecureDeviceIdStore implements DeviceIdStore {
  static const String _installKey = 'refresh_ai_install_uuid';
  static const String _deviceIdKey = 'refresh_ai_registered_device_id';

  static const FlutterSecureStorage _secure = FlutterSecureStorage();
  String? _cachedInstallId;
  String? _cachedDeviceId;

  @override
  Future<String> getOrCreateInstallId() async {
    if (_cachedInstallId != null && _cachedInstallId!.isNotEmpty) {
      return _cachedInstallId!;
    }
    String? stored;
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      stored = prefs.getString(_installKey);
      if (stored == null || stored.trim().length < 16) {
        stored = generateSecureInstallUuid();
        await prefs.setString(_installKey, stored);
      }
    } else {
      try {
        stored = await _secure.read(key: _installKey);
      } catch (_) {
        stored = null;
      }
      if (stored == null || stored.trim().length < 16) {
        stored = generateSecureInstallUuid();
        try {
          await _secure.write(key: _installKey, value: stored);
        } catch (_) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_installKey, stored);
        }
      }
    }
    _cachedInstallId = stored.trim();
    return _cachedInstallId!;
  }

  @override
  Future<String?> getRegisteredDeviceId() async {
    if (_cachedDeviceId != null) return _cachedDeviceId;
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      _cachedDeviceId = prefs.getString(_deviceIdKey);
      return _cachedDeviceId;
    }
    try {
      _cachedDeviceId = await _secure.read(key: _deviceIdKey);
    } catch (_) {
      final prefs = await SharedPreferences.getInstance();
      _cachedDeviceId = prefs.getString(_deviceIdKey);
    }
    return _cachedDeviceId;
  }

  @override
  Future<void> setRegisteredDeviceId(String? deviceId) async {
    _cachedDeviceId = deviceId;
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      if (deviceId == null || deviceId.isEmpty) {
        await prefs.remove(_deviceIdKey);
      } else {
        await prefs.setString(_deviceIdKey, deviceId);
      }
      return;
    }
    try {
      if (deviceId == null || deviceId.isEmpty) {
        await _secure.delete(key: _deviceIdKey);
      } else {
        await _secure.write(key: _deviceIdKey, value: deviceId);
      }
    } catch (_) {
      final prefs = await SharedPreferences.getInstance();
      if (deviceId == null || deviceId.isEmpty) {
        await prefs.remove(_deviceIdKey);
      } else {
        await prefs.setString(_deviceIdKey, deviceId);
      }
    }
  }
}

class InMemoryDeviceIdStore implements DeviceIdStore {
  InMemoryDeviceIdStore({String? initialInstallId, String? initialDeviceId})
      : _installId = initialInstallId ?? 'test-install-uuid-0000-000000000001',
        _deviceId = initialDeviceId;

  final String _installId;
  String? _deviceId;

  @override
  Future<String> getOrCreateInstallId() async => _installId;

  @override
  Future<String?> getRegisteredDeviceId() async => _deviceId;

  @override
  Future<void> setRegisteredDeviceId(String? deviceId) async {
    _deviceId = deviceId;
  }
}
