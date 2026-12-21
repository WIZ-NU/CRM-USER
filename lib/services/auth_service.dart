import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crm_user/core/core.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AuthService {
  AuthService({FirebaseAuth? auth, FirebaseFirestore? db})
      : _auth = auth ?? FirebaseAuth.instance,
        _db = db ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _profile(String uid) =>
      _db.collection(Collections.users).doc(uid);

  Stream<User?> authChanges() => _auth.authStateChanges();

  User? get currentUser => _auth.currentUser;

  Future<Agent> loadAgent(String uid) async {
    final doc = await _profile(uid).get();
    if (!doc.exists) {
      throw const AppException(
        'No sales account found for this login. Admins should use the admin app.',
      );
    }
    return Agent.fromDoc(doc);
  }

  Future<void> signIn(String email, String password) async {
    final cred = await _auth.signInWithEmailAndPassword(email: email, password: password);
    try {
      await loadAgent(cred.user!.uid);
    } catch (_) {
      await _auth.signOut();
      rethrow;
    }
  }

  Future<void> signUp({
    required String name,
    required String email,
    required String phone,
    required String role,
    required String password,
  }) async {
    final cred = await _auth.createUserWithEmailAndPassword(email: email, password: password);
    final user = cred.user!;
    try {
      await user.updateDisplayName(name);
      final agent = Agent(
        id: user.uid,
        name: name,
        email: email,
        phone: phone,
        role: role,
        createdBy: 'self',
      );
      await _profile(user.uid).set(agent.toCreateMap());
    } catch (_) {
      // Roll back so the email isn't stuck as "already in use" with no profile.
      try {
        await user.delete();
      } catch (_) {
        await _auth.signOut();
      }
      rethrow;
    }
  }

  Future<void> sendPasswordReset(String email) => _auth.sendPasswordResetEmail(email: email);

  Future<void> signOut() => _auth.signOut();
}
