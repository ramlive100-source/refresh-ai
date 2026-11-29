import 'package:refresh_ai_flutter/core/network/api_client.dart';
import 'package:refresh_ai_flutter/features/tools/tools_models.dart';

class ToolsRepository {
  const ToolsRepository(this._api);

  final ApiClient _api;

  Future<List<ToolDescriptorModel>> listTools() async {
    final decoded = await _api.getJson('/api/v1/tools') as Map<String, dynamic>;
    final raw = (decoded['tools'] as List<dynamic>?) ?? <dynamic>[];
    return raw
        .map((e) => ToolDescriptorModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<ToolAuditRecordModel>> listAudits() async {
    final decoded = await _api.getJson('/api/v1/tools/executions') as Map<String, dynamic>;
    final raw = (decoded['items'] as List<dynamic>?) ?? <dynamic>[];
    return raw
        .map((e) => ToolAuditRecordModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<ToolExecutionResultModel> executeTool({
    required String name,
    required Map<String, dynamic> arguments,
    bool confirmed = false,
  }) async {
    final decoded = await _api.postJson(
      '/api/v1/tools/$name/execute',
      body: <String, dynamic>{
        'arguments': arguments,
        'confirmed': confirmed,
      },
    );
    return ToolExecutionResultModel.fromJson(decoded as Map<String, dynamic>);
  }
}

