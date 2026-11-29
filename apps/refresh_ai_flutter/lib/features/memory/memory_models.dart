enum MemoryCategoryType {
  personalPreferences('personal_preferences', 'Personal Preferences'),
  communicationPreferences('communication_preferences', 'Communication'),
  goals('goals', 'Goals'),
  ongoingProjects('ongoing_projects', 'Ongoing Projects'),
  nonSensitiveContext('non_sensitive_context', 'Context'),
  userApprovedFacts('user_approved_facts', 'Approved Facts');

  const MemoryCategoryType(this.wireName, this.label);

  final String wireName;
  final String label;

  static MemoryCategoryType fromWire(String? raw) {
    for (final cat in values) {
      if (cat.wireName == raw) return cat;
    }
    return MemoryCategoryType.nonSensitiveContext;
  }
}

class MemoryItemModel {
  const MemoryItemModel({
    required this.id,
    required this.category,
    required this.content,
    required this.source,
    required this.confidence,
    required this.userApproved,
    required this.isActive,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String category;
  final String content;
  final String source;
  final double confidence;
  final bool userApproved;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  MemoryCategoryType get categoryType => MemoryCategoryType.fromWire(category);

  factory MemoryItemModel.fromJson(Map<String, dynamic> json) => MemoryItemModel(
        id: json['id'] as String,
        category: (json['category'] as String?) ?? 'non_sensitive_context',
        content: (json['content'] as String?) ?? '',
        source: (json['source'] as String?) ?? 'user_created',
        confidence: (json['confidence'] as num?)?.toDouble() ?? 1.0,
        userApproved: (json['user_approved'] as bool?) ?? false,
        isActive: (json['is_active'] as bool?) ?? true,
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
      );
}

