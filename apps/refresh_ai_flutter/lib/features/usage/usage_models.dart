class UsageModelBreakdownModel {
  const UsageModelBreakdownModel({
    required this.provider,
    required this.model,
    required this.requests,
    required this.inputTokens,
    required this.outputTokens,
    required this.estimatedCostUsd,
  });

  final String provider;
  final String model;
  final int requests;
  final int inputTokens;
  final int outputTokens;
  final double estimatedCostUsd;

  factory UsageModelBreakdownModel.fromJson(Map<String, dynamic> json) =>
      UsageModelBreakdownModel(
        provider: (json['provider'] as String?) ?? 'gemini',
        model: (json['model'] as String?) ?? '',
        requests: (json['requests'] as num?)?.toInt() ?? 0,
        inputTokens: (json['input_tokens'] as num?)?.toInt() ?? 0,
        outputTokens: (json['output_tokens'] as num?)?.toInt() ?? 0,
        estimatedCostUsd:
            double.tryParse('${json['estimated_cost_usd'] ?? 0}') ?? 0.0,
      );
}

class UsageRecordModel {
  const UsageRecordModel({
    required this.id,
    required this.provider,
    required this.model,
    required this.inputTokens,
    required this.outputTokens,
    required this.estimatedCost,
    required this.createdAt,
    this.latencyMs,
  });

  final String id;
  final String provider;
  final String model;
  final int inputTokens;
  final int outputTokens;
  final double estimatedCost;
  final int? latencyMs;
  final DateTime createdAt;

  factory UsageRecordModel.fromJson(Map<String, dynamic> json) =>
      UsageRecordModel(
        id: (json['id'] as String?) ?? '',
        provider: (json['provider'] as String?) ?? 'gemini',
        model: (json['model'] as String?) ?? '',
        inputTokens: (json['input_tokens'] as num?)?.toInt() ?? 0,
        outputTokens: (json['output_tokens'] as num?)?.toInt() ?? 0,
        estimatedCost: double.tryParse('${json['estimated_cost'] ?? 0}') ?? 0.0,
        latencyMs: (json['latency_ms'] as num?)?.toInt(),
        createdAt: DateTime.parse(json['created_at'] as String),
      );
}

class UsageSummaryModel {
  const UsageSummaryModel({
    this.totalRequests = 0,
    this.totalInputTokens = 0,
    this.totalOutputTokens = 0,
    this.totalTokens = 0,
    this.estimatedCostUsd = 0.0,
    this.averageLatencyMs,
    this.byModel = const <UsageModelBreakdownModel>[],
    this.recentRecords = const <UsageRecordModel>[],
  });

  final int totalRequests;
  final int totalInputTokens;
  final int totalOutputTokens;
  final int totalTokens;
  final double estimatedCostUsd;
  final double? averageLatencyMs;
  final List<UsageModelBreakdownModel> byModel;
  final List<UsageRecordModel> recentRecords;

  factory UsageSummaryModel.fromJson(Map<String, dynamic> json) =>
      UsageSummaryModel(
        totalRequests: (json['total_requests'] as num?)?.toInt() ?? 0,
        totalInputTokens: (json['total_input_tokens'] as num?)?.toInt() ?? 0,
        totalOutputTokens: (json['total_output_tokens'] as num?)?.toInt() ?? 0,
        totalTokens: (json['total_tokens'] as num?)?.toInt() ?? 0,
        estimatedCostUsd:
            double.tryParse('${json['estimated_cost_usd'] ?? 0}') ?? 0.0,
        averageLatencyMs: (json['average_latency_ms'] as num?)?.toDouble(),
        byModel: ((json['by_model'] as List<dynamic>?) ?? <dynamic>[])
            .map((e) => UsageModelBreakdownModel.fromJson(e as Map<String, dynamic>))
            .toList(),
        recentRecords: ((json['recent_records'] as List<dynamic>?) ?? <dynamic>[])
            .map((e) => UsageRecordModel.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

