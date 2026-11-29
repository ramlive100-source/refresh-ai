import 'package:refresh_ai_flutter/core/network/api_client.dart';
import 'package:refresh_ai_flutter/core/network/sse_client.dart';
import 'package:refresh_ai_flutter/features/chat/chat_models.dart';

class ConversationPageResult {
  const ConversationPageResult({
    required this.items,
    required this.total,
    required this.hasMore,
  });

  final List<ConversationSummaryModel> items;
  final int total;
  final bool hasMore;
}

class ChatRepository {
  const ChatRepository(this._api);

  final ApiClient _api;

  Future<ConversationSummaryModel> createConversation({String? title}) async {
    final decoded = await _api.postJson(
      '/api/v1/conversations',
      body: <String, dynamic>{if (title != null && title.trim().isNotEmpty) 'title': title.trim()},
    );
    return ConversationSummaryModel.fromJson(decoded as Map<String, dynamic>);
  }

  Future<ConversationPageResult> listConversations({
    String? status,
    String? search,
    int limit = 25,
    int offset = 0,
  }) async {
    final query = <String, String>{
      'limit': '$limit',
      'offset': '$offset',
      if (status != null && status.isNotEmpty) 'status': status,
      if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
    };
    final decoded = await _api.getJson('/api/v1/conversations', query: query) as Map<String, dynamic>;
    final rawItems = (decoded['items'] as List<dynamic>?) ?? <dynamic>[];
    final pagination = (decoded['pagination'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    return ConversationPageResult(
      items: rawItems
          .map((e) => ConversationSummaryModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      total: (pagination['total'] as num?)?.toInt() ?? rawItems.length,
      hasMore: (pagination['has_more'] as bool?) ?? false,
    );
  }

  Future<ConversationDetailModel> getConversation(String id) async {
    final decoded = await _api.getJson('/api/v1/conversations/$id');
    return ConversationDetailModel.fromJson(decoded as Map<String, dynamic>);
  }

  Future<ConversationSummaryModel> updateConversation(
    String id, {
    String? title,
    String? status,
  }) async {
    final decoded = await _api.patchJson(
      '/api/v1/conversations/$id',
      body: <String, dynamic>{
        'title': ?title,
        'status': ?status,
      },
    );
    return ConversationSummaryModel.fromJson(decoded as Map<String, dynamic>);
  }

  Future<void> deleteConversation(String id) async {
    await _api.deleteJson('/api/v1/conversations/$id');
  }

  Future<void> submitFeedback({
    required String conversationId,
    required String messageId,
    required int rating,
    String? comment,
  }) async {
    await _api.postJson(
      '/api/v1/feedback',
      body: <String, dynamic>{
        'conversation_id': conversationId,
        'message_id': messageId,
        'rating': rating,
        if (comment != null && comment.trim().isNotEmpty) 'comment': comment.trim(),
      },
    );
  }

  Stream<SseEvent> streamMessage({
    required String conversationId,
    required String content,
    required String clientRequestId,
    String? regenerateMessageId,
    required SseCancelToken cancelToken,
  }) {
    return streamSsePost(
      apiClient: _api,
      path: '/api/v1/conversations/$conversationId/stream',
      body: <String, dynamic>{
        'content': content,
        'client_request_id': clientRequestId,
        'regenerate_message_id': ?regenerateMessageId,
        'use_tools': true,
      },
      cancelToken: cancelToken,
    );
  }
}
