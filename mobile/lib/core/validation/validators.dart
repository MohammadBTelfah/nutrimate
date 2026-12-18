import '../../l10n/app_localizations.dart';

/// Converts Arabic-Indic / Persian digits and Arabic decimal separators to ASCII.
String normalizeDigits(String input) {
  final buf = StringBuffer();
  for (final r in input.runes) {
    if (r >= 0x0660 && r <= 0x0669) {
      buf.writeCharCode(0x30 + r - 0x0660);
    } else if (r >= 0x06F0 && r <= 0x06F9) {
      buf.writeCharCode(0x30 + r - 0x06F0);
    } else if (r == 0x066B || r == 0x060C) {
      buf.write('.');
    } else {
      buf.writeCharCode(r);
    }
  }
  return buf.toString().trim();
}

/// Parses a non-negative number; [signed] also accepts a leading minus sign.
double? parseNumber(String? input, {bool signed = false}) {
  if (input == null) return null;
  final s = normalizeDigits(input).replaceAll(',', '.').replaceAll('−', '-').trim();
  if (!RegExp(signed ? r'^-?\d+(\.\d+)?$' : r'^\d+(\.\d+)?$').hasMatch(s)) return null;
  return double.tryParse(s);
}

final _emailRe = RegExp(r"^[^\s@<>]+@[^\s@<>]+\.[^\s@<>]{2,}$");

/// Form validators returning localized messages (null = valid).
class Validators {
  const Validators(this.t);
  final AppLocalizations t;

  String? required(String? v) => (v == null || v.trim().isEmpty) ? t.errRequired : null;

  String? email(String? v) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return t.errRequired;
    if (s.length > 254 || !_emailRe.hasMatch(s)) return t.errEmail;
    return null;
  }

  String? newPassword(String? v) {
    final s = v ?? '';
    if (s.isEmpty) return t.errRequired;
    if (s.length < 8) return t.errPasswordShort;
    if (!RegExp(r'[A-Za-z؀-ۿ]').hasMatch(s) || !RegExp(r'\d').hasMatch(s)) {
      return t.errPasswordWeak;
    }
    return null;
  }

  String? Function(String?) matches(String Function() other) =>
      (v) => (v ?? '').isEmpty ? t.errRequired : (v != other() ? t.errPasswordMismatch : null);

  String? Function(String?) numberIn(num min, num max) => (v) {
        if (v == null || v.trim().isEmpty) return t.errRequired;
        final n = parseNumber(v, signed: min < 0);
        if (n == null) return t.errInvalidNumber;
        if (n < min || n > max) return t.errNumberRange('$min', '$max');
        return null;
      };
}
