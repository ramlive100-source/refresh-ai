import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:refresh_ai_flutter/app/app_providers.dart';
import 'package:refresh_ai_flutter/core/network/api_client.dart';
import 'package:refresh_ai_flutter/features/usage/usage_models.dart';

class UsageState {
  const UsageState({
    this.summary = const UsageSummaryModel(),
    this.loading = false,
    this.errorMessage,
  });

  final UsageSummaryModel summary;
  final bool loading;
  final String? errorMessage;

  UsageState copyWith({
    UsageSummaryModel? summary,
    bool? loading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return UsageState(
      summary: summary ?? this.summary,
      loading: loading ?? this.loading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class UsageController extends Notifier<UsageState> {
  @override
  UsageState build() {
    final (isAuthenticated, _) = ref.watch(
      authControllerProvider.select((s) => (s.isAuthenticated, s.user?.id)),
    );
    if (isAuthenticated) {
      Future.microtask(refresh);
    }
    return const UsageState();
  }

  Future<void> refresh() async {
    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated) return;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final summary = await ref.read(usageRepositoryProvider).getSummary();
      state = state.copyWith(summary: summary, loading: false);
    } on ApiException catch (err) {
      state = state.copyWith(loading: false, errorMessage: err.message);
    } catch (err) {
      state = state.copyWith(loading: false, errorMessage: err.toString());
    }
  }
}
