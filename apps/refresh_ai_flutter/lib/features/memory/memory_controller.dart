import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:refresh_ai_flutter/app/app_providers.dart';
import 'package:refresh_ai_flutter/core/network/api_client.dart';
import 'package:refresh_ai_flutter/features/memory/memory_models.dart';

class MemoryState {
  const MemoryState({
    this.items = const <MemoryItemModel>[],
    this.selectedCategory,
    this.search = '',
    this.loading = false,
    this.errorMessage,
  });

  final List<MemoryItemModel> items;
  final String? selectedCategory;
  final String search;
  final bool loading;
  final String? errorMessage;

  MemoryState copyWith({
    List<MemoryItemModel>? items,
    String? selectedCategory,
    bool clearCategory = false,
    String? search,
    bool? loading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return MemoryState(
      items: items ?? this.items,
      selectedCategory: clearCategory ? null : (selectedCategory ?? this.selectedCategory),
      search: search ?? this.search,
      loading: loading ?? this.loading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class MemoryController extends Notifier<MemoryState> {
  @override
  MemoryState build() {
    final (isAuthenticated, _) = ref.watch(
      authControllerProvider.select((s) => (s.isAuthenticated, s.user?.id)),
    );
    if (isAuthenticated) {
      Future.microtask(refresh);
    }
    return const MemoryState();
  }

  Future<void> refresh() async {
    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated) return;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final items = await ref.read(memoryRepositoryProvider).listMemories(
            category: state.selectedCategory,
            search: state.search,
          );
      state = state.copyWith(items: items, loading: false);
    } on ApiException catch (err) {
      state = state.copyWith(loading: false, errorMessage: err.message);
    } catch (err) {
      state = state.copyWith(loading: false, errorMessage: err.toString());
    }
  }

  Future<void> setCategoryFilter(String? category) async {
    state = state.copyWith(
      selectedCategory: category,
      clearCategory: category == null,
    );
    await refresh();
  }

  Future<void> setSearch(String query) async {
    state = state.copyWith(search: query);
    await refresh();
  }

  Future<String?> addMemory({required String category, required String content}) async {
    try {
      await ref.read(memoryRepositoryProvider).createMemory(
            category: category,
            content: content,
          );
      await refresh();
      return null;
    } on ApiException catch (err) {
      return err.message;
    } catch (err) {
      return err.toString();
    }
  }

  Future<String?> updateMemory(
    String id, {
    String? category,
    String? content,
    bool? userApproved,
    bool? isActive,
  }) async {
    try {
      await ref.read(memoryRepositoryProvider).updateMemory(
            id,
            category: category,
            content: content,
            userApproved: userApproved,
            isActive: isActive,
          );
      await refresh();
      return null;
    } on ApiException catch (err) {
      return err.message;
    } catch (err) {
      return err.toString();
    }
  }

  Future<void> approveCandidate(String id) async {
    await updateMemory(id, userApproved: true, isActive: true);
  }

  Future<void> deleteMemory(String id) async {
    try {
      await ref.read(memoryRepositoryProvider).deleteMemory(id);
      await refresh();
    } on ApiException catch (err) {
      state = state.copyWith(errorMessage: err.message);
    }
  }

  Future<int> clearAll() async {
    try {
      final count = await ref.read(memoryRepositoryProvider).clearAll();
      await refresh();
      return count;
    } on ApiException catch (err) {
      state = state.copyWith(errorMessage: err.message);
      return 0;
    }
  }
}
