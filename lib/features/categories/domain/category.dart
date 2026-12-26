class MarketplaceCategory {
  const MarketplaceCategory({
    required this.id,
    required this.slug,
    required this.nameAr,
    this.nameFr,
    this.parentId,
  });

  final String id;
  final String slug;
  final String nameAr;
  final String? nameFr;
  final String? parentId;

  factory MarketplaceCategory.fromJson(Map<String, dynamic> json) =>
      MarketplaceCategory(
        id: json['id'] as String,
        slug: json['slug'] as String,
        nameAr: json['name_ar'] as String,
        nameFr: json['name_fr'] as String?,
        parentId: json['parent_id'] as String?,
      );
}
