import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:refresh_ai_flutter/app/app_providers.dart';
import 'package:refresh_ai_flutter/core/network/api_client.dart';
import 'package:refresh_ai_flutter/core/network/sse_client.dart';
import 'package:refresh_ai_flutter/features/chat/chat_models.dart';

class ActiveChatState {
  const ActiveChatState({
    this.conversation,
    this.messages = const <ChatMessageModel>[],
    this.memoryCandidates = const <MemoryCandidateBadge>[],
    this.activeToolNotice,
    this.loading = false,
    this.streaming = false,
    this.errorMessage,
    this.failedPrompt,
    this.failedClientRequestId,
  });

  final ConversationSummaryModel? conversation;
  final List<ChatMessageModel> messages;
  final List<MemoryCandidateBadge> memoryCandidates;
  final String? activeToolNotice;
  final bool loading;
  final bool streaming;
  final String? errorMessage;
  final String? failedPrompt;
  final String? failedClientRequestId;

  ActiveChatState copyWith({
    ConversationSummaryModel? conversation,
    List<ChatMessageModel>? messages,
    List<MemoryCandidateBadge>? memoryCandidates,
    String? activeToolNotice,
    bool? loading,
    bool? streaming,
    String? errorMessage,
    String? failedPrompt,
    String? failedClientRequestId,
    bool clearConversation = false,
    bool clearToolNotice = false,
    bool clearError = false,
    bool clearFailure = false,
  }) {
    return ActiveChatState(
      conversation: clearConversation ? null : (conversation ?? this.conversation),
      messages: messages ?? this.messages,
      memoryCandidates: memoryCandidates ?? this.memoryCandidates,
      activeToolNotice: clearToolNotice ? null : (activeToolNotice ?? this.activeToolNotice),
      loading: loading ?? this.loading,
      streaming: streaming ?? this.streaming,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      failedPrompt: clearFailure ? null : (failedPrompt ?? this.failedPrompt),
      failedClientRequestId:
          clearFailure ? null : (failedClientRequestId ?? this.failedClientRequestId),
    );
  }
}

class ChatController extends Notifier<ActiveChatState> {
  SseCancelToken? _cancelToken;
  String? _loadingConversationId;

  @override
  ActiveChatState build() {
    ref.watch(authControllerProvider.select((s) => (s.isAuthenticated, s.user?.id)));
    _cancelToken?.cancel();
    _cancelToken = null;
    _loadingConversationId = null;
    ref.onDispose(() {
      _cancelToken?.cancel();
    });
    return const ActiveChatState();
  }

  Future<void> loadConversation(String conversationId) async {
    if (state.streaming || _loadingConversationId == conversationId) return;
    if (state.conversation?.id == conversationId && state.errorMessage == null) return;
    _loadingConversationId = conversationId;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final repo = ref.read(chatRepositoryProvider);
      final detail = await repo.getConversation(conversationId);
      state = ActiveChatState(
        conversation: detail.conversation,
        messages: detail.messages,
      );
    } on ApiException catch (err) {
      state = state.copyWith(loading: false, errorMessage: err.message);
    } catch (err) {
      state = state.copyWith(loading: false, errorMessage: err.toString());
    } finally {
      if (_loadingConversationId == conversationId) {
        _loadingConversationId = null;
      }
    }
  }

  void startNewConversation() {
    _cancelToken?.cancel();
    _cancelToken = null;
    state = const ActiveChatState();
  }

  Future<bool> sendPrompt(
    String rawPrompt, {
    String? existingClientRequestId,
    String? regenerateMessageId,
  }) async {
    final prompt = rawPrompt.trim();
    if (prompt.isEmpty || state.streaming) return false;

    final repo = ref.read(chatRepositoryProvider);
    final reqId = existingClientRequestId ?? 'cli-${DateTime.now().microsecondsSinceEpoch}';
    state = state.copyWith(
      streaming: true,
      clearError: true,
      clearFailure: true,
      clearToolNotice: true,
    );

    var conv = state.conversation;
    SseCancelToken? activeCancelToken;
    String activeAssistId = 'local-assistant-$reqId';
    final contentBuf = StringBuffer();
    try {
      if (conv == null) {
        conv = await repo.createConversation();
        state = state.copyWith(conversation: conv);
      }

      final now = DateTime.now();
      final tempUserId = 'local-user-$reqId';
      final tempAssistId = activeAssistId;

      final currentMsgs = List<ChatMessageModel>.from(state.messages);
      if (regenerateMessageId != null) {
        currentMsgs.removeWhere((m) => m.id == regenerateMessageId);
      } else if (existingClientRequestId == null) {
        currentMsgs.add(
          ChatMessageModel(
            id: tempUserId,
            conversationId: conv.id,
            role: 'user',
            content: prompt,
            status: 'completed',
            createdAt: now,
            clientRequestId: reqId,
          ),
        );
      } else {
        // Remove previous failed assistant bubble before retrying
        currentMsgs.removeWhere(
          (m) => m.role == 'assistant' && (m.clientRequestId == reqId || m.isFailed),
        );
      }

      currentMsgs.add(
        ChatMessageModel(
          id: tempAssistId,
          conversationId: conv.id,
          role: 'assistant',
          content: '',
          status: 'streaming',
          createdAt: now,
          clientRequestId: reqId,
        ),
      );
      state = state.copyWith(messages: currentMsgs);

      final cancelToken = SseCancelToken();
      activeCancelToken = cancelToken;
      _cancelToken = cancelToken;

      await for (final ev in repo.streamMessage(
        conversationId: conv.id,
        content: prompt,
        clientRequestId: reqId,
        regenerateMessageId: regenerateMessageId,
        cancelToken: cancelToken,
      )) {
        if (cancelToken.isCancelled) {
          break;
        }
        if (ev.event == 'message_start') {
          final userJson = ev.data['user_message'];
          final assistId = ev.data['assistant_message_id'] as String?;
          final updated = List<ChatMessageModel>.from(state.messages);
          if (userJson is Map<String, dynamic>) {
            final realUser = ChatMessageModel.fromJson(userJson);
            final uIdx = updated.indexWhere((m) => m.id == tempUserId);
            if (uIdx >= 0) updated[uIdx] = realUser;
          }
          if (assistId != null && assistId.isNotEmpty) {
            final aIdx = updated.indexWhere((m) => m.id == activeAssistId);
            if (aIdx >= 0) {
              updated[aIdx] = updated[aIdx].copyWith(id: assistId);
              activeAssistId = assistId;
            }
          }
          state = state.copyWith(messages: updated);
        } else if (ev.event == 'token') {
          final delta = (ev.data['delta'] as String?) ?? '';
          if (delta.isNotEmpty) {
            contentBuf.write(delta);
            _updateAssistantMessage(
              activeAssistId,
              content: contentBuf.toString(),
              status: 'streaming',
            );
          }
        } else if (ev.event == 'tool_call') {
          final name = (ev.data['name'] as String?) ?? 'tool';
          state = state.copyWith(activeToolNotice: 'Running controlled tool: $name');
        } else if (ev.event == 'tool_result') {
          final name = (ev.data['name'] as String?) ?? 'tool';
          state = state.copyWith(activeToolNotice: 'Verified tool output: $name');
        } else if (ev.event == 'message_done') {
          final msgJson = ev.data['assistant_message'];
          final updated = List<ChatMessageModel>.from(state.messages);
          if (msgJson is Map<String, dynamic>) {
            final finalMsg = ChatMessageModel.fromJson(msgJson);
            final idx = updated.indexWhere((m) => m.id == activeAssistId || m.id == finalMsg.id);
            if (idx >= 0) {
              updated[idx] = finalMsg;
            } else {
              updated.add(finalMsg);
            }
          }
          final candsRaw = (ev.data['memory_candidates'] as List<dynamic>?) ?? <dynamic>[];
          final cands = candsRaw
              .map((e) => MemoryCandidateBadge.fromJson(e as Map<String, dynamic>))
              .toList();
          final nextTitle = ev.data['conversation_title'] as String?;
          final updatedConv = (nextTitle != null && nextTitle.isNotEmpty && state.conversation != null)
              ? state.conversation!.copyWith(title: nextTitle)
              : state.conversation;
          state = state.copyWith(
            conversation: updatedConv,
            messages: updated,
            streaming: false,
            clearToolNotice: true,
            memoryCandidates: <MemoryCandidateBadge>[...state.memoryCandidates, ...cands],
          );
          _cancelToken = null;
          ref.read(conversationsControllerProvider.notifier).refresh();
          ref.read(usageControllerProvider.notifier).refresh();
          return true;
        } else if (ev.event == 'error') {
          final errMsg = (ev.data['message'] as String?) ?? 'Generation failed.';
          final status = (ev.data['status'] as String?) ?? 'failed';
          _updateAssistantMessage(
            activeAssistId,
            content: contentBuf.toString(),
            status: status,
            errorCode: ev.data['code'] as String?,
            errorMessage: errMsg,
          );
          state = state.copyWith(
            streaming: false,
            clearToolNotice: true,
            errorMessage: status == 'cancelled' ? null : errMsg,
            failedPrompt: status == 'cancelled' ? null : prompt,
            failedClientRequestId: status == 'cancelled' ? null : reqId,
          );
          _cancelToken = null;
          return false;
        }
      }

      if (cancelToken.isCancelled) {
        _updateAssistantMessage(
          activeAssistId,
          content: contentBuf.toString(),
          status: 'cancelled',
          errorMessage: 'Generation stopped.',
        );
        state = state.copyWith(streaming: false, clearToolNotice: true);
        return false;
      }

      state = state.copyWith(streaming: false, clearToolNotice: true);
      return true;
    } on ApiException catch (err) {
      if (activeCancelToken?.isCancelled ?? false) {
        _updateAssistantMessage(
          activeAssistId,
          content: contentBuf.toString(),
          status: 'cancelled',
          errorMessage: 'Generation stopped.',
        );
        state = state.copyWith(streaming: false, clearToolNotice: true);
        return false;
      }
      _markTrailingStreamingFailed(err.message);
      state = state.copyWith(
        streaming: false,
        clearToolNotice: true,
        errorMessage: err.message,
        failedPrompt: prompt,
        failedClientRequestId: reqId,
      );
      return false;
    } catch (err) {
      if (activeCancelToken?.isCancelled ?? false) {
        _updateAssistantMessage(
          activeAssistId,
          content: contentBuf.toString(),
          status: 'cancelled',
          errorMessage: 'Generation stopped.',
        );
        state = state.copyWith(streaming: false, clearToolNotice: true);
        return false;
      }
      _markTrailingStreamingFailed(err.toString());
      state = state.copyWith(
        streaming: false,
        clearToolNotice: true,
        errorMessage: err.toString(),
        failedPrompt: prompt,
        failedClientRequestId: reqId,
      );
      return false;
    } finally {
      _cancelToken = null;
    }
  }

  void stopGeneration() {
    _cancelToken?.cancel();
  }

  Future<void> retryLastFailed() async {
    final prompt = state.failedPrompt;
    final reqId = state.failedClientRequestId;
    if (prompt == null || prompt.isEmpty) return;
    await sendPrompt(prompt, existingClientRequestId: reqId);
  }

  Future<void> retryFailedMessage(ChatMessageModel failedMsg) async {
    if (state.streaming) return;
    if (state.failedPrompt != null &&
        (failedMsg.clientRequestId == null ||
            failedMsg.clientRequestId == state.failedClientRequestId)) {
      await retryLastFailed();
      return;
    }
    final priorUser = _findPrecedingUserMessage(failedMsg);
    if (priorUser == null) return;
    await sendPrompt(
      priorUser.content,
      existingClientRequestId: failedMsg.clientRequestId,
      regenerateMessageId: failedMsg.clientRequestId == null ? failedMsg.id : null,
    );
  }

  Future<void> regenerateAssistantMessage(ChatMessageModel assistantMsg) async {
    if (state.streaming) return;
    final priorUser = _findPrecedingUserMessage(assistantMsg);
    if (priorUser == null) return;
    await sendPrompt(priorUser.content, regenerateMessageId: assistantMsg.id);
  }

  ChatMessageModel? _findPrecedingUserMessage(ChatMessageModel assistantMsg) {
    final msgs = state.messages;
    final idx = msgs.indexWhere((m) => m.id == assistantMsg.id);
    if (idx <= 0) return null;
    for (var i = idx - 1; i >= 0; i -= 1) {
      if (msgs[i].isUser) return msgs[i];
    }
    return null;
  }

  Future<void> submitMessageFeedback(ChatMessageModel assistantMsg, int rating) async {
    final convId = state.conversation?.id ?? assistantMsg.conversationId;
    if (convId.isEmpty || assistantMsg.id.startsWith('local-')) return;
    final updated = state.messages
        .map((m) => m.id == assistantMsg.id ? m.copyWith(feedbackRating: rating) : m)
        .toList();
    state = state.copyWith(messages: updated);
    try {
      await ref.read(chatRepositoryProvider).submitFeedback(
            conversationId: convId,
            messageId: assistantMsg.id,
            rating: rating,
          );
    } on ApiException catch (err) {
      state = state.copyWith(errorMessage: err.message);
    }
  }

  Future<void> approveMemoryCandidate(MemoryCandidateBadge candidate) async {
    await ref.read(memoryControllerProvider.notifier).approveCandidate(candidate.id);
    final updated = state.memoryCandidates
        .map((c) => c.id == candidate.id ? c.copyWith(resolved: true) : c)
        .toList();
    state = state.copyWith(memoryCandidates: updated);
  }

  Future<void> dismissMemoryCandidate(MemoryCandidateBadge candidate) async {
    await ref.read(memoryControllerProvider.notifier).deleteMemory(candidate.id);
    final updated = state.memoryCandidates.where((c) => c.id != candidate.id).toList();
    state = state.copyWith(memoryCandidates: updated);
  }

  void _updateAssistantMessage(
    String id, {
    required String content,
    required String status,
    String? errorCode,
    String? errorMessage,
  }) {
    final updated = state.messages
        .map(
          (m) => m.id == id
              ? m.copyWith(
                  content: content,
                  status: status,
                  errorCode: errorCode,
                  errorMessage: errorMessage,
                )
              : m,
        )
        .toList();
    state = state.copyWith(messages: updated);
  }

  void _markTrailingStreamingFailed(String message) {
    final updated = state.messages
        .map(
          (m) => m.isStreaming
              ? m.copyWith(status: 'failed', errorMessage: message)
              : m,
        )
        .toList();
    state = state.copyWith(messages: updated);
  }
}

