class ToolDescriptorModel {
  const ToolDescriptorModel({
    required this.name,
    required this.description,
    required this.permissionPolicy,
    required this.requiresConfirmation,
    required this.enabled,
    required this.inputSchema,
  });

  final String name;
  final String description;
  final String permissionPolicy;
  final bool requiresConfirmation;
  final bool enabled;
  final Map<String, dynamic> inputSchema;

  factory ToolDescriptorModel.fromJson(Map<String, dynamic> json) =>
      ToolDescriptorModel(
        name: (json['name'] as String?) ?? '',
        description: (json['description'] as String?) ?? '',
        permissionPolicy: (json['permission_policy'] as String?) ?? 'read_only',
        requiresConfirmation: (json['requires_confirmation'] as bool?) ?? false,
        enabled: (json['enabled'] as bool?) ?? false,
        inputSchema: (json['input_schema'] as Map<String, dynamic>?) ?? <String, dynamic>{},
      );
}

class ToolExecutionResultModel {
  const ToolExecutionResultModel({
    required this.executionId,
    required this.toolName,
    required this.status,
    this.result,
    this.error,
    this.executedAt,
  });

  final String executionId;
  final String toolName;
  final String status;
  final Map<String, dynamic>? result;
  final String? error;
  final DateTime? executedAt;

  factory ToolExecutionResultModel.fromJson(Map<String, dynamic> json) =>
      ToolExecutionResultModel(
        executionId: (json['execution_id'] as String?) ?? '',
        toolName: (json['tool_name'] as String?) ?? '',
        status: (json['status'] as String?) ?? 'completed',
        result: json['result'] is Map<String, dynamic>
            ? json['result'] as Map<String, dynamic>
            : null,
        error: json['error'] as String?,
        executedAt: json['executed_at'] is String
            ? DateTime.tryParse(json['executed_at'] as String)
            : null,
      );
}

class ToolAuditRecordModel {
  const ToolAuditRecordModel({
    required this.id,
    required this.toolName,
    required this.inputSummary,
    required this.status,
    required this.createdAt,
    this.resultSummary,
  });

  final String id;
  final String toolName;
  final String inputSummary;
  final String? resultSummary;
  final String status;
  final DateTime createdAt;

  factory ToolAuditRecordModel.fromJson(Map<String, dynamic> json) =>
      ToolAuditRecordModel(
        id: (json['id'] as String?) ?? '',
        toolName: (json['tool_name'] as String?) ?? '',
        inputSummary: (json['input_summary'] as String?) ?? '',
        resultSummary: json['result_summary'] as String?,
        status: (json['status'] as String?) ?? '',
        createdAt: DateTime.parse(json['created_at'] as String),
      );
}

