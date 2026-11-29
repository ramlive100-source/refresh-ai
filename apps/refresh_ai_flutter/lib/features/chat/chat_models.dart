class ConversationSummaryModel {
  const ConversationSummaryModel({
    required this.id,
    required this.title,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    required this.messageCount,
    this.lastMessagePreview,
  });

  final String id;
  final String title;
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int messageCount;
  final String? lastMessagePreview;

  bool get isArchived => status == 'archived';

  ConversationSummaryModel copyWith({
    String? title,
    String? status,
    DateTime? updatedAt,
    int? messageCount,
    String? lastMessagePreview,
  }) {
    return ConversationSummaryModel(
      id: id,
      title: title ?? this.title,
      status: status ?? this.status,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      messageCount: messageCount ?? this.messageCount,
      lastMessagePreview: lastMessagePreview ?? this.lastMessagePreview,
    );
  }

  factory ConversationSummaryModel.fromJson(Map<String, dynamic> json) =>
      ConversationSummaryModel(
        id: json['id'] as String,
        title: (json['title'] as String?) ?? 'New Conversation',
        status: (json['status'] as String?) ?? 'active',
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
        messageCount: (json['message_count'] as num?)?.toInt() ?? 0,
        lastMessagePreview: json['last_message_preview'] as String?,
      );
}

class ChatMessageModel {
  const ChatMessageModel({
    required this.id,
    required this.conversationId,
    required this.role,
    required this.content,
    required this.status,
    required this.createdAt,
    this.model,
    this.tokenUsage,
    this.clientRequestId,
    this.errorCode,
    this.errorMessage,
    this.feedbackRating,
  });

  final String id;
  final String conversationId;
  final String role;
  final String content;
  final String status;
  final DateTime createdAt;
  final String? model;
  final Map<String, dynamic>? tokenUsage;
  final String? clientRequestId;
  final String? errorCode;
  final String? errorMessage;
  final int? feedbackRating;

  bool get isUser => role == 'user';
  bool get isStreaming => status == 'streaming';
  bool get isFailed => status == 'failed';
  bool get isCancelled => status == 'cancelled';

  ChatMessageModel copyWith({
    String? id,
    String? content,
    String? status,
    String? model,
    Map<String, dynamic>? tokenUsage,
    String? errorCode,
    String? errorMessage,
    int? feedbackRating,
  }) {
    return ChatMessageModel(
      id: id ?? this.id,
      conversationId: conversationId,
      role: role,
      content: content ?? this.content,
      status: status ?? this.status,
      createdAt: createdAt,
      model: model ?? this.model,
      tokenUsage: tokenUsage ?? this.tokenUsage,
      clientRequestId: clientRequestId,
      errorCode: errorCode ?? this.errorCode,
      errorMessage: errorMessage ?? this.errorMessage,
      feedbackRating: feedbackRating ?? this.feedbackRating,
    );
  }

  factory ChatMessageModel.fromJson(Map<String, dynamic> json) => ChatMessageModel(
        id: json['id'] as String,
        conversationId: (json['conversation_id'] as String?) ?? '',
        role: (json['role'] as String?) ?? 'assistant',
        content: (json['content'] as String?) ?? '',
        status: (json['status'] as String?) ?? 'completed',
        createdAt: DateTime.parse(json['created_at'] as String),
        model: json['model'] as String?,
        tokenUsage: json['token_usage'] is Map<String, dynamic>
            ? json['token_usage'] as Map<String, dynamic>
            : null,
        clientRequestId: json['client_request_id'] as String?,
        errorCode: json['error_code'] as String?,
        errorMessage: json['error_message'] as String?,
      );
}

class MemoryCandidateBadge {
  const MemoryCandidateBadge({
    required this.id,
    required this.category,
    required this.content,
    required this.confidence,
    this.resolved = false,
  });

  final String id;
  final String category;
  final String content;
  final double confidence;
  final bool resolved;

  MemoryCandidateBadge copyWith({bool? resolved}) => MemoryCandidateBadge(
        id: id,
        category: category,
        content: content,
        confidence: confidence,
        resolved: resolved ?? this.resolved,
      );

  factory MemoryCandidateBadge.fromJson(Map<String, dynamic> json) => MemoryCandidateBadge(
        id: json['id'] as String,
        category: (json['category'] as String?) ?? 'non_sensitive_context',
        content: (json['content'] as String?) ?? '',
        confidence: (json['confidence'] as num?)?.toDouble() ?? 0.7,
      );
}

class ConversationDetailModel {
  const ConversationDetailModel({
    required this.conversation,
    required this.messages,
  });

  final ConversationSummaryModel conversation;
  final List<ChatMessageModel> messages;

  factory ConversationDetailModel.fromJson(Map<String, dynamic> json) =>
      ConversationDetailModel(
        conversation: ConversationSummaryModel.fromJson(
          json['conversation'] as Map<String, dynamic>,
        ),
        messages: ((json['messages'] as List<dynamic>?) ?? <dynamic>[])
            .map((e) => ChatMessageModel.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

