class Wilaya {
  const Wilaya({required this.code, required this.nameAr, this.nameFr});

  final String code;
  final String nameAr;
  final String? nameFr;

  factory Wilaya.fromJson(Map<String, dynamic> json) => Wilaya(
        code: json['code'] as String,
        nameAr: json['name_ar'] as String,
        nameFr: json['name_fr'] as String?,
      );
}

class Commune {
  const Commune({
    required this.id,
    required this.wilayaCode,
    required this.nameAr,
    this.nameFr,
  });

  final String id;
  final String wilayaCode;
  final String nameAr;
  final String? nameFr;

  factory Commune.fromJson(Map<String, dynamic> json) => Commune(
        id: json['id'] as String,
        wilayaCode: json['wilaya_code'] as String,
        nameAr: json['name_ar'] as String,
        nameFr: json['name_fr'] as String?,
      );
}
