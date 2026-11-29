import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:refresh_ai_flutter/core/config/app_config.dart';
import 'package:refresh_ai_flutter/core/network/api_client.dart';
import 'package:refresh_ai_flutter/core/storage/device_id_store.dart';
import 'package:refresh_ai_flutter/core/storage/local_storage.dart';
import 'package:refresh_ai_flutter/core/widgets/connection_banner.dart';
import 'package:refresh_ai_flutter/features/auth/auth_controller.dart';
import 'package:refresh_ai_flutter/features/auth/auth_models.dart';
import 'package:refresh_ai_flutter/features/auth/auth_repository.dart';
import 'package:refresh_ai_flutter/features/chat/chat_controller.dart';
import 'package:refresh_ai_flutter/features/chat/chat_repository.dart';
import 'package:refresh_ai_flutter/features/conversations/conversations_controller.dart';
import 'package:refresh_ai_flutter/features/devices/device_controller.dart';
import 'package:refresh_ai_flutter/features/devices/device_repository.dart';
import 'package:refresh_ai_flutter/features/memory/memory_controller.dart';
import 'package:refresh_ai_flutter/features/memory/memory_repository.dart';
import 'package:refresh_ai_flutter/features/settings/settings_controller.dart';
import 'package:refresh_ai_flutter/features/settings/settings_repository.dart';
import 'package:refresh_ai_flutter/features/tools/tools_controller.dart';
import 'package:refresh_ai_flutter/features/tools/tools_repository.dart';
import 'package:refresh_ai_flutter/features/usage/usage_controller.dart';
import 'package:refresh_ai_flutter/features/usage/usage_repository.dart';

final localPreferencesStoreProvider = Provider<LocalPreferencesStore>(
  (ref) => LocalPreferencesStore(),
);

final deviceIdStoreProvider = Provider<DeviceIdStore>(
  (ref) => FlutterSecureDeviceIdStore(),
);

class BackendEndpointController extends Notifier<String> {
  @override
  String build() {
    if (AppConfig.allowCustomEndpointEditing) {
      Future.microtask(_loadSaved);
    }
    return AppConfig.defaultBackendBaseUrl;
  }

  Future<void> _loadSaved() async {
    if (!AppConfig.allowCustomEndpointEditing) return;
    final store = ref.read(localPreferencesStoreProvider);
    final currentDefault = AppConfig.defaultBackendBaseUrl;
    final prevDefault = await store.getBackendUrlBuildDefault();
    final saved = await store.getBackendUrl();

    if (prevDefault != currentDefault) {
      await store.setBackendUrlBuildDefault(currentDefault);
      if (saved != null && prevDefault != null && saved.trim() == prevDefault.trim()) {
        await store.setBackendUrl(currentDefault);
        state = currentDefault;
        ref.read(backendHealthControllerProvider.notifier).checkHealth();
        return;
      }
    }

    if (saved != null &&
        saved.trim().isNotEmpty &&
        AppConfig.validateBackendUrl(saved) == null) {
      state = saved.trim();
      ref.read(backendHealthControllerProvider.notifier).checkHealth();
    }
  }

  Future<String?> setBackendUrl(String raw) async {
    if (!AppConfig.allowCustomEndpointEditing) {
      return 'Endpoint override is disabled in release builds.';
    }
    final err = AppConfig.validateBackendUrl(raw);
    if (err != null) return err;
    final normalized = raw.trim().replaceAll(RegExp(r'/+$'), '');
    await ref.read(localPreferencesStoreProvider).setBackendUrl(normalized);
    state = normalized;
    await ref.read(backendHealthControllerProvider.notifier).checkHealth();
    return null;
  }
}

final backendEndpointProvider = NotifierProvider<BackendEndpointController, String>(
  BackendEndpointController.new,
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => FirebaseAuthRepository(),
);

final apiClientProvider = Provider<ApiClient>((ref) {
  final authRepo = ref.watch(authRepositoryProvider);
  final deviceStore = ref.watch(deviceIdStoreProvider);
  return ApiClient(
    baseUrlProvider: () => ref.read(backendEndpointProvider),
    tokenProvider: ({bool forceRefresh = false}) =>
        authRepo.getIdToken(forceRefresh: forceRefresh),
    deviceHeadersProvider: () async {
      final installId = await deviceStore.getOrCreateInstallId();
      final devId = await deviceStore.getRegisteredDeviceId();
      return <String, String>{
        'X-Device-Install-Id': installId,
        if (devId != null && devId.isNotEmpty) 'X-Device-Id': devId,
      };
    },
    onSessionExpired: (reason) {
      ref.read(authControllerProvider.notifier).handleSessionExpired(reason);
    },
    onDeviceBlocked: (code, message) {
      ref.read(authControllerProvider.notifier).handleDeviceBlocked(code, message);
    },
  );
});

class BackendHealthController extends Notifier<BackendHealthStatus> {
  @override
  BackendHealthStatus build() {
    Future.microtask(checkHealth);
    return BackendHealthStatus.checking;
  }

  Future<void> checkHealth() async {
    try {
      final api = ref.read(apiClientProvider);
      final decoded = await api.getJson('/ready', authenticated: false)
          as Map<String, dynamic>;
      state = BackendHealthStatus(
        reachable: true,
        providerConfigured: (decoded['provider_configured'] as bool?) ?? false,
        databaseStatus: (decoded['database'] as String?) ?? 'ok',
      );
    } on ApiException catch (err) {
      state = BackendHealthStatus(
        reachable: false,
        providerConfigured: false,
        databaseStatus: 'unreachable',
        errorMessage: err.message,
      );
    } catch (err) {
      state = BackendHealthStatus(
        reachable: false,
        providerConfigured: false,
        databaseStatus: 'unreachable',
        errorMessage: 'Unable to reach REFRESH AI backend: $err',
      );
    }
  }
}

final backendHealthControllerProvider =
    NotifierProvider<BackendHealthController, BackendHealthStatus>(
  BackendHealthController.new,
);

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

final deviceRepositoryProvider = Provider<DeviceRepository>(
  (ref) => DeviceRepository(ref.watch(apiClientProvider)),
);
final chatRepositoryProvider = Provider<ChatRepository>(
  (ref) => ChatRepository(ref.watch(apiClientProvider)),
);
final memoryRepositoryProvider = Provider<MemoryRepository>(
  (ref) => MemoryRepository(ref.watch(apiClientProvider)),
);
final toolsRepositoryProvider = Provider<ToolsRepository>(
  (ref) => ToolsRepository(ref.watch(apiClientProvider)),
);
final usageRepositoryProvider = Provider<UsageRepository>(
  (ref) => UsageRepository(ref.watch(apiClientProvider)),
);
final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepository(ref.watch(apiClientProvider)),
);

final devicesControllerProvider =
    NotifierProvider<DevicesController, DevicesState>(
  DevicesController.new,
);
final chatControllerProvider = NotifierProvider<ChatController, ActiveChatState>(
  ChatController.new,
);
final conversationsControllerProvider =
    NotifierProvider<ConversationsController, ConversationsState>(
  ConversationsController.new,
);
final memoryControllerProvider = NotifierProvider<MemoryController, MemoryState>(
  MemoryController.new,
);
final toolsControllerProvider = NotifierProvider<ToolsController, ToolsState>(
  ToolsController.new,
);
final usageControllerProvider = NotifierProvider<UsageController, UsageState>(
  UsageController.new,
);
final settingsControllerProvider =
    NotifierProvider<SettingsController, SettingsState>(
  SettingsController.new,
);
