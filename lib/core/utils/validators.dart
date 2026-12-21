import 'formatters.dart';

typedef FieldValidator = String? Function(String? value);

abstract final class Validators {
  static final _email = RegExp(r'^[\w.+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}$');
  static final _name = RegExp(r"^[A-Za-z][A-Za-z .'-]*$");
  static final _mobile = RegExp(r'^[6-9]\d{9}$');

  static String? name(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Enter a name';
    if (v.length < 2) return 'Name is too short';
    if (v.length > 50) return 'Keep it under 50 characters';
    if (!_name.hasMatch(v)) return 'Use letters only';
    return null;
  }

  static String? email(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Enter an email';
    if (!_email.hasMatch(v)) return 'Enter a valid email';
    return null;
  }

  static String? phone(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Enter a mobile number';
    if (!_mobile.hasMatch(normalizePhone(v))) return 'Enter a valid 10-digit mobile number';
    return null;
  }

  /// For creating or changing a password.
  static String? newPassword(String? value) {
    final v = value ?? '';
    if (v.isEmpty) return 'Enter a password';
    if (v.length < 8) return 'Use at least 8 characters';
    if (v.length > 64) return 'Password is too long';
    if (!RegExp(r'[A-Za-z]').hasMatch(v) || !RegExp(r'\d').hasMatch(v)) {
      return 'Use a mix of letters and numbers';
    }
    if (v.contains(' ')) return 'Spaces are not allowed';
    return null;
  }

  /// For sign-in. Rules are not repeated here, only presence.
  static String? password(String? value) {
    if (value == null || value.isEmpty) return 'Enter your password';
    return null;
  }

  static FieldValidator confirm(String Function() original) {
    return (value) {
      if (value == null || value.isEmpty) return 'Re-enter the password';
      if (value != original()) return 'Passwords do not match';
      return null;
    };
  }

  static String? role(String? value) {
    if (value == null || value.isEmpty) return 'Select a role';
    return null;
  }

  static String? requirement(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Describe what the customer needs';
    if (v.length < 5) return 'Add a few more details';
    if (v.length > 300) return 'Keep it under 300 characters';
    return null;
  }

  static String? callNote(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Add a short note about the call';
    if (v.length < 5) return 'Note is too short';
    if (v.length > 500) return 'Keep it under 500 characters';
    return null;
  }

  static String? optionalText(String? value, {int max = 300}) {
    if ((value?.trim().length ?? 0) > max) return 'Keep it under $max characters';
    return null;
  }

  static String? selected(Object? value, String message) => value == null ? message : null;
}
