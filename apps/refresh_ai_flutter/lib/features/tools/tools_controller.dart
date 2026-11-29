import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:refresh_ai_flutter/app/app_providers.dart';
import 'package:refresh_ai_flutter/core/network/api_client.dart';
import 'package:refresh_ai_flutter/features/tools/tools_models.dart';

class ToolsState {
  const ToolsState({
    this.tools = const <ToolDescriptorModel>[],
    this.audits = const <ToolAuditRecordModel>[],
    this.lastResult,
    this.loading = false,
    this.executing = false,
    this.errorMessage,
  });

  final List<ToolDescriptorModel> tools;
  final List<ToolAuditRecordModel> audits;
  final ToolExecutionResultModel? lastResult;
  final bool loading;
  final bool executing;
  final String? errorMessage;

  ToolsState copyWith({
    List<ToolDescriptorModel>? tools,
    List<ToolAuditRecordModel>? audits,
    ToolExecutionResultModel? lastResult,
    bool? loading,
    bool? executing,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ToolsState(
      tools: tools ?? this.tools,
      audits: audits ?? this.audits,
      lastResult: lastResult ?? this.lastResult,
      loading: loading ?? this.loading,
      executing: executing ?? this.executing,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class ToolsController extends Notifier<ToolsState> {
  @override
  ToolsState build() {
    final isAuthenticated = ref.watch(
      authControllerProvider.select((s) => s.isAuthenticated),
    );
    if (isAuthenticated) {
      Future.microtask(refresh);
    }
    return const ToolsState();
  }

  Future<void> refresh() async {
    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated) return;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final repo = ref.read(toolsRepositoryProvider);
      final tools = await repo.listTools();
      final audits = await repo.listAudits();
      state = state.copyWith(tools: tools, audits: audits, loading: false);
    } on ApiException catch (err) {
      state = state.copyWith(loading: false, errorMessage: err.message);
    } catch (err) {
      state = state.copyWith(loading: false, errorMessage: err.toString());
    }
  }

  Future<ToolExecutionResultModel?> runTool({
    required String name,
    required Map<String, dynamic> arguments,
    bool confirmed = false,
  }) async {
    state = state.copyWith(executing: true, clearError: true);
    try {
      final repo = ref.read(toolsRepositoryProvider);
      final res = await repo.executeTool(
        name: name,
        arguments: arguments,
        confirmed: confirmed,
      );
      final audits = await repo.listAudits();
      state = state.copyWith(
        executing: false,
        lastResult: res,
        audits: audits,
      );
      return res;
    } on ApiException catch (err) {
      state = state.copyWith(executing: false, errorMessage: err.message);
      return null;
    } catch (err) {
      state = state.copyWith(executing: false, errorMessage: err.toString());
      return null;
    }
  }
}
