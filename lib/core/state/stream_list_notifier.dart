import 'dart:async';

import 'package:flutter/foundation.dart';

import '../utils/app_exception.dart';

/// Base for providers that mirror a Firestore query for the signed-in user.
///
/// Call [bind] with the current uid (null on sign-out). It is called from a
/// ProxyProvider `update`, which runs during build, so it deliberately does
/// not call notifyListeners itself.
abstract class StreamListNotifier<T> extends ChangeNotifier {
  List<T> _items = const [];
  bool _loading = false;
  String? _error;
  String? _uid;
  StreamSubscription<List<T>>? _sub;

  List<T> get items => _items;
  bool get loading => _loading;
  String? get error => _error;
  String? get uid => _uid;

  @protected
  Stream<List<T>> watch(String uid);

  void bind(String? uid) {
    if (uid == _uid) return;
    _uid = uid;
    _sub?.cancel();
    _sub = null;
    _items = const [];
    _error = null;
    _loading = uid != null;
    if (uid != null) _subscribe(uid);
  }

  void retry() {
    final uid = _uid;
    if (uid == null) return;
    _sub?.cancel();
    _loading = true;
    _error = null;
    notifyListeners();
    _subscribe(uid);
  }

  void _subscribe(String uid) {
    _sub = watch(uid).listen(
      (data) {
        _items = data;
        _loading = false;
        _error = null;
        notifyListeners();
      },
      onError: (Object e) {
        _loading = false;
        _error = describeError(e);
        notifyListeners();
      },
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
