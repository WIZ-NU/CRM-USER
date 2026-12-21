import 'dart:async';

import 'package:crm_user/core/core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../services/auth_service.dart';

enum AuthStatus { unknown, signedOut, signedIn }

class AuthProvider extends ChangeNotifier {
  AuthProvider({AuthService? service}) : _service = service ?? AuthService();

  final AuthService _service;
  StreamSubscription<User?>? _sub;
  int _seq = 0;

  /// While sign-up is running the auth user exists before its profile
  /// document does; ignore auth events until both are in place.
  bool _signingUp = false;

  AuthStatus _status = AuthStatus.unknown;
  Agent? _agent;

  AuthStatus get status => _status;
  Agent? get agent => _agent;
  String? get uid => _status == AuthStatus.signedIn ? _agent?.id : null;

  void start() {
    _sub ??= _service.authChanges().listen((user) {
      if (!_signingUp) _onUserChanged(user);
    });
  }

  Future<void> _onUserChanged(User? user) async {
    final seq = ++_seq;
    if (user == null) {
      _set(AuthStatus.signedOut, null);
      return;
    }
    try {
      final agent = await _service.loadAgent(user.uid);
      if (seq == _seq) _set(AuthStatus.signedIn, agent);
    } catch (_) {
      if (seq == _seq) {
        _set(AuthStatus.signedOut, null);
        await _service.signOut();
      }
    }
  }

  void _set(AuthStatus status, Agent? agent) {
    _status = status;
    _agent = agent;
    notifyListeners();
  }

  Future<void> signIn(String email, String password) =>
      _service.signIn(email.trim().toLowerCase(), password);

  Future<void> signUp({
    required String name,
    required String email,
    required String phone,
    required String role,
    required String password,
  }) async {
    _signingUp = true;
    try {
      await _service.signUp(
        name: name.trim(),
        email: email.trim().toLowerCase(),
        phone: normalizePhone(phone),
        role: role,
        password: password,
      );
    } finally {
      _signingUp = false;
    }
    await _onUserChanged(_service.currentUser);
  }

  Future<void> sendPasswordReset(String email) =>
      _service.sendPasswordReset(email.trim().toLowerCase());

  Future<void> signOut() => _service.signOut();

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
