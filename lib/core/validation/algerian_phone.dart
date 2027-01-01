/// Normalizes Algerian mobile numbers to E.164 format.
class AlgerianPhone {
  AlgerianPhone._();

  static String? normalize(String value) {
    final digits = value.replaceAll(RegExp(r'[^0-9+]'), '');
    if (RegExp(r'^0[567][0-9]{8}$').hasMatch(digits)) {
      return '+213${digits.substring(1)}';
    }
    if (RegExp(r'^\\+213[567][0-9]{8}$').hasMatch(digits)) {
      return digits;
    }
    return null;
  }
}
