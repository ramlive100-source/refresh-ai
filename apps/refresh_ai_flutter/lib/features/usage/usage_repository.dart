import 'package:refresh_ai_flutter/core/network/api_client.dart';
import 'package:refresh_ai_flutter/features/usage/usage_models.dart';

class UsageRepository {
  const UsageRepository(this._api);

  final ApiClient _api;

  Future<UsageSummaryModel> getSummary() async {
    final decoded = await _api.getJson('/api/v1/usage/summary');
    return UsageSummaryModel.fromJson(decoded as Map<String, dynamic>);
  }
}

