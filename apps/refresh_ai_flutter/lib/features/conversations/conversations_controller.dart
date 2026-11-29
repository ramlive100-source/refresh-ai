import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:refresh_ai_flutter/app/app_providers.dart';
import 'package:refresh_ai_flutter/core/network/api_client.dart';
import 'package:refresh_ai_flutter/features/chat/chat_models.dart';

class ConversationsState {
  const ConversationsState({
    this.items = const <ConversationSummaryModel>[],
    this.search = '',
    this.statusFilter = 'active',
    this.loading = false,
    this.loadingMore = false,
    this.hasMore = false,
    this.errorMessage,
  });

  final List<ConversationSummaryModel> items;
  final String search;
  final String statusFilter;
  final bool loading;
  final bool loadingMore;
  final bool hasMore;
  final String? errorMessage;

  ConversationsState copyWith({
    List<ConversationSummaryModel>? items,
    String? search,
    String? statusFilter,
    bool? loading,
    bool? loadingMore,
    bool? hasMore,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ConversationsState(
      items: items ?? this.items,
      search: search ?? this.search,
      statusFilter: statusFilter ?? this.statusFilter,
      loading: loading ?? this.loading,
      loadingMore: loadingMore ?? this.loadingMore,
      hasMore: hasMore ?? this.hasMore,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class ConversationsController extends Notifier<ConversationsState> {
  static const int _pageSize = 25;

  @override
  ConversationsState build() {
    final (isAuthenticated, _) = ref.watch(
      authControllerProvider.select((s) => (s.isAuthenticated, s.user?.id)),
    );
    if (isAuthenticated) {
      Future.microtask(refresh);
    }
    return const ConversationsState();
  }

  Future<void> refresh() async {
    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated) return;

    state = state.copyWith(loading: true, clearError: true);
    try {
      final repo = ref.read(chatRepositoryProvider);
      final page = await repo.listConversations(
        status: state.statusFilter == 'all' ? null : state.statusFilter,
        search: state.search,
        limit: _pageSize,
        offset: 0,
      );
      state = state.copyWith(
        items: page.items,
        hasMore: page.hasMore,
        loading: false,
      );
    } on ApiException catch (err) {
      state = state.copyWith(loading: false, errorMessage: err.message);
    } catch (err) {
      state = state.copyWith(loading: false, errorMessage: err.toString());
    }
  }

  Future<void> loadMore() async {
    if (state.loadingMore || !state.hasMore) return;
    state = state.copyWith(loadingMore: true, clearError: true);
    try {
      final repo = ref.read(chatRepositoryProvider);
      final page = await repo.listConversations(
        status: state.statusFilter == 'all' ? null : state.statusFilter,
        search: state.search,
        limit: _pageSize,
        offset: state.items.length,
      );
      state = state.copyWith(
        items: <ConversationSummaryModel>[...state.items, ...page.items],
        hasMore: page.hasMore,
        loadingMore: false,
      );
    } on ApiException catch (err) {
      state = state.copyWith(loadingMore: false, errorMessage: err.message);
    }
  }

  Future<void> setSearch(String query) async {
    state = state.copyWith(search: query);
    await refresh();
  }

  Future<void> setStatusFilter(String status) async {
    state = state.copyWith(statusFilter: status);
    await refresh();
  }

  Future<void> renameConversation(String id, String title) async {
    state = state.copyWith(clearError: true);
    try {
      final repo = ref.read(chatRepositoryProvider);
      await repo.updateConversation(id, title: title);
      await refresh();
    } on ApiException catch (err) {
      state = state.copyWith(errorMessage: err.message);
    } catch (err) {
      state = state.copyWith(errorMessage: err.toString());
    }
  }

  Future<void> toggleArchive(ConversationSummaryModel conv) async {
    state = state.copyWith(clearError: true);
    try {
      final repo = ref.read(chatRepositoryProvider);
      await repo.updateConversation(
        conv.id,
        status: conv.isArchived ? 'active' : 'archived',
      );
      await refresh();
    } on ApiException catch (err) {
      state = state.copyWith(errorMessage: err.message);
    } catch (err) {
      state = state.copyWith(errorMessage: err.toString());
    }
  }

  Future<void> deleteConversation(String id) async {
    state = state.copyWith(clearError: true);
    try {
      final repo = ref.read(chatRepositoryProvider);
      await repo.deleteConversation(id);
      if (ref.read(chatControllerProvider).conversation?.id == id) {
        ref.read(chatControllerProvider.notifier).startNewConversation();
      }
      await refresh();
    } on ApiException catch (err) {
      state = state.copyWith(errorMessage: err.message);
    } catch (err) {
      state = state.copyWith(errorMessage: err.toString());
    }
  }
}
