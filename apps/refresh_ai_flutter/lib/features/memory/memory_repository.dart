import 'package:refresh_ai_flutter/core/network/api_client.dart';
import 'package:refresh_ai_flutter/features/memory/memory_models.dart';

class MemoryRepository {
  const MemoryRepository(this._api);

  final ApiClient _api;

  Future<List<MemoryItemModel>> listMemories({
    String? category,
    String? search,
  }) async {
    final query = <String, String>{
      'limit': '100',
      if (category != null && category.isNotEmpty) 'category': category,
      if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
    };
    final decoded = await _api.getJson('/api/v1/memories', query: query) as Map<String, dynamic>;
    final rawItems = (decoded['items'] as List<dynamic>?) ?? <dynamic>[];
    return rawItems
        .map((e) => MemoryItemModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<MemoryItemModel> createMemory({
    required String category,
    required String content,
  }) async {
    final decoded = await _api.postJson(
      '/api/v1/memories',
      body: <String, dynamic>{
        'category': category,
        'content': content.trim(),
        'source': 'user_created',
        'user_approved': true,
      },
    );
    return MemoryItemModel.fromJson(decoded as Map<String, dynamic>);
  }

  Future<MemoryItemModel> updateMemory(
    String id, {
    String? category,
    String? content,
    bool? userApproved,
    bool? isActive,
  }) async {
    final decoded = await _api.patchJson(
      '/api/v1/memories/$id',
      body: <String, dynamic>{
        'category': ?category,
        if (content != null) 'content': content.trim(),
        'user_approved': ?userApproved,
        'is_active': ?isActive,
      },
    );
    return MemoryItemModel.fromJson(decoded as Map<String, dynamic>);
  }

  Future<void> deleteMemory(String id) async {
    await _api.deleteJson('/api/v1/memories/$id');
  }

  Future<int> clearAll() async {
    final decoded = await _api.deleteJson('/api/v1/memories') as Map<String, dynamic>;
    return (decoded['deleted_count'] as num?)?.toInt() ?? 0;
  }
}
