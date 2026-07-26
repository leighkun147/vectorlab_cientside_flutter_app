/// Ethiopian mobile: fixed 09 prefix + exactly 8 more digits.
/// Mirrors TMA `lib/phone.js`.
abstract final class EthiopianPhone {
  static const prefix = '09';
  static const localDigits = 8;

  static String digitsOnly(String? value) =>
      (value ?? '').replaceAll(RegExp(r'\D'), '');

  static String localPart(String? value) {
    final digits = digitsOnly(value);
    if (digits.isEmpty) return '';
    if (digits.startsWith('2519') && digits.length >= 12) {
      return digits.substring(4, 12);
    }
    if (digits.startsWith('09') && digits.length >= 10) {
      return digits.substring(2, 10);
    }
    if (digits.startsWith('9') && digits.length >= 9) {
      return digits.substring(1, 9);
    }
    return digits.length > localDigits
        ? digits.substring(0, localDigits)
        : digits;
  }

  static String compose09(String localEight) {
    final local = digitsOnly(localEight);
    final clipped = local.length > localDigits
        ? local.substring(0, localDigits)
        : local;
    return '$prefix$clipped';
  }

  /// Returns normalized `09XXXXXXXX` or an error message.
  static ({bool ok, String? phone, String? error}) validate09(String input) {
    final digits = digitsOnly(input);
    var local = digits;

    if (digits.startsWith('2519')) {
      local = digits.substring(4);
    } else if (digits.startsWith('09')) {
      local = digits.substring(2);
    } else if (digits.startsWith('9') && digits.length == 9) {
      local = digits.substring(1);
    } else if (digits.startsWith('0') && !digits.startsWith('09')) {
      return (
        ok: false,
        phone: null,
        error: 'Phone must start with 09. Enter the 8 digits after 09.',
      );
    }

    if (local.length != localDigits) {
      return (ok: false, phone: null, error: 'Enter exactly 8 digits after 09.');
    }
    if (!RegExp(r'^\d{8}$').hasMatch(local)) {
      return (
        ok: false,
        phone: null,
        error: 'Phone digits only — no letters or symbols.',
      );
    }
    return (ok: true, phone: compose09(local), error: null);
  }
}

const ethiopiaRegions = [
  'Addis Ababa',
  'Afar',
  'Amhara',
  'Benishangul-Gumuz',
  'Central Ethiopia',
  'Dire Dawa',
  'Gambela',
  'Harari',
  'Oromia',
  'Sidama',
  'Somali',
  'South Ethiopia',
  'South West Ethiopia',
  'Tigray',
];
