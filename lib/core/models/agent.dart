import 'package:cloud_firestore/cloud_firestore.dart';

import '../utils/formatters.dart';

/// A sales user. Stored in `users/{uid}`.
class Agent {
  const Agent({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.role,
    this.createdBy,
    this.createdAt,
  });

  final String id;
  final String name;
  final String email;
  final String phone;
  final String role;

  /// `self` when the user signed up from the app, otherwise the admin uid.
  final String? createdBy;
  final DateTime? createdAt;

  factory Agent.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return Agent(
      id: doc.id,
      name: (d['name'] as String?) ?? '',
      email: (d['email'] as String?) ?? '',
      phone: (d['phone'] as String?) ?? '',
      role: (d['role'] as String?) ?? '',
      createdBy: d['createdBy'] as String?,
      createdAt: readDate(d['createdAt']),
    );
  }

  Map<String, dynamic> toCreateMap() => {
        'name': name,
        'email': email,
        'phone': phone,
        'role': role,
        'createdBy': createdBy,
        'createdAt': FieldValue.serverTimestamp(),
      };
}
