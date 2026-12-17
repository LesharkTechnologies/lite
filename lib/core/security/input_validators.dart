import 'package:uuid/uuid.dart';

/// Client-side validation for UX. The API remains the authority.
///
/// Keep these rules aligned with `SECURITY.md` §2.1 and the Go validators.
abstract final class AppValidators {
  static final RegExp _e164 = RegExp(r'^\+[1-9]\d{7,14}$');
  static final RegExp _kenyanMobile = RegExp(r'^\+254[17]\d{8}$');
  static final RegExp _otp = RegExp(r'^\d{6}$');
  static final RegExp _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$');
  static final RegExp _control = RegExp(r'[\u0000-\u001F\u007F]');
  static final RegExp _controlExceptNewlines = RegExp(
    r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]',
  );
  static final RegExp _spacesAndPunctuation = RegExp(r'[\s()\-]');

  /// Normalises Kenyan numbers to E.164. Returns `null` when invalid.
  static String? normalizeKenyanPhone(String input) {
    var value = input.replaceAll(_spacesAndPunctuation, '');
    if (value.startsWith('00')) value = value.substring(2);
    if (value.startsWith('0')) {
      value = '+254${value.substring(1)}';
    } else if (value.startsWith('254')) {
      // Already in international form without the plus.
      value = '+$value';
    } else if (value.startsWith('7') || value.startsWith('1')) {
      value = '+254$value';
    }
    return _kenyanMobile.hasMatch(value) ? value : null;
  }

  static String? phone(String? input) {
    final raw = input?.trim() ?? '';
    if (raw.isEmpty) return 'Enter your phone number';
    final normalized = normalizeKenyanPhone(raw);
    if (normalized == null || !_e164.hasMatch(normalized)) {
      return 'Use a valid Kenyan number, e.g. 0712 345 678';
    }
    return null;
  }

  static String? otp(String? input) {
    final value = input?.trim() ?? '';
    if (!_otp.hasMatch(value)) return 'Enter the 6-digit code';
    return null;
  }

  static String? name(String? input) {
    final value = input?.trim() ?? '';
    if (value.length < 2) return 'Enter your name';
    if (value.length > 80) return 'Name must be 80 characters or fewer';
    if (_control.hasMatch(value)) return 'Remove unusual characters';
    return null;
  }

  static String? username(String? input) {
    final value = input?.trim() ?? '';
    if (value.length < 3) return 'Username must be at least 3 characters';
    if (value.length > 30) return 'Username must be 30 characters or fewer';
    if (!RegExp(r'^[a-zA-Z0-9_.-]+$').hasMatch(value)) {
      return 'Only letters, numbers, dots, hyphens, and underscores allowed';
    }
    return null;
  }

  static String? password(String? input) {
    final value = input ?? '';
    if (value.length < 6) return 'Password must be at least 6 characters';
    if (value.length > 72) return 'Password must be 72 characters or fewer';
    return null;
  }

  static String? email(String? input) {
    final value = input?.trim() ?? '';
    if (value.isEmpty) return null;
    if (value.length > 254 || !_email.hasMatch(value)) {
      return 'Enter a valid email address';
    }
    return null;
  }

  static String? description(String? input, {int max = 2000}) {
    final value = input?.trim() ?? '';
    if (value.length > max) return 'Use $max characters or fewer';
    if (_controlExceptNewlines.hasMatch(value)) {
      return 'Remove unusual characters';
    }
    return null;
  }

  static String? money(String? input, {double max = 10000000}) {
    final value = input?.trim().replaceAll(',', '') ?? '';
    if (value.isEmpty) return 'Enter an amount';
    final parsed = double.tryParse(value);
    if (parsed == null || !parsed.isFinite) return 'Enter a valid amount';
    if (parsed < 0) return 'Amount cannot be negative';
    if (parsed > max) return 'Amount is too large';
    if (value.contains('.')) {
      final decimals = value.split('.').last;
      if (decimals.length > 2) return 'Use at most 2 decimal places';
    }
    return null;
  }

  static String? uuid(String? input) {
    final value = input?.trim() ?? '';
    try {
      Uuid.parse(value);
      return null;
    } on FormatException {
      return 'Invalid identifier';
    }
  }

  static String? requiredText(String? input, {int max = 200}) {
    final value = input?.trim() ?? '';
    if (value.isEmpty) return 'This field is required';
    if (value.length > max) return 'Use $max characters or fewer';
    if (_control.hasMatch(value)) return 'Remove unusual characters';
    return null;
  }

  /// Escapes SQL `LIKE` wildcards when the user should not control them.
  static String escapeLike(String value) {
    return value
        .replaceAll('\\', '\\\\')
        .replaceAll('%', '\\%')
        .replaceAll('_', '\\_');
  }
}
