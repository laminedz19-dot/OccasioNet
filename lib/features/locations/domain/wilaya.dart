class Wilaya {
  const Wilaya({required this.code, required this.nameAr, this.nameFr});

  final String code;
  final String nameAr;
  final String? nameFr;

  factory Wilaya.fromJson(Map<String, dynamic> json) => Wilaya(
        code: json['code'].toString().padLeft(2, '0'),
        nameAr: json['name_ar'] as String,
        nameFr: json['name_latin'] as String?,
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
        id: json['id'].toString(),
        wilayaCode: json['wilaya_code'].toString().padLeft(2, '0'),
        nameAr: json['name_ar'] as String,
        nameFr: json['name_latin'] as String?,
      );
}
