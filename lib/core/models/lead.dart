import 'package:cloud_firestore/cloud_firestore.dart';

import '../utils/formatters.dart';
import 'lead_status.dart';

class Lead {
  const Lead({
    required this.id,
    required this.name,
    required this.phone,
    required this.requirement,
    required this.status,
    required this.assignedTo,
    required this.assignedName,
    required this.createdBy,
    required this.addedByAdmin,
    this.lastNote,
    this.callCount = 0,
    this.createdAt,
    this.updatedAt,
    this.lastCalledAt,
  });

  final String id;
  final String name;
  final String phone;
  final String requirement;
  final LeadStatus status;
  final String assignedTo;
  final String assignedName;
  final String createdBy;
  final bool addedByAdmin;
  final String? lastNote;
  final int callCount;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? lastCalledAt;

  factory Lead.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return Lead(
      id: doc.id,
      name: (d['name'] as String?) ?? '',
      phone: (d['phone'] as String?) ?? '',
      requirement: (d['requirement'] as String?) ?? '',
      status: LeadStatus.parse(d['status']),
      assignedTo: (d['assignedTo'] as String?) ?? '',
      assignedName: (d['assignedName'] as String?) ?? '',
      createdBy: (d['createdBy'] as String?) ?? '',
      addedByAdmin: (d['addedByAdmin'] as bool?) ?? false,
      lastNote: d['lastNote'] as String?,
      callCount: (d['callCount'] as num?)?.toInt() ?? 0,
      createdAt: readDate(d['createdAt']),
      updatedAt: readDate(d['updatedAt']),
      lastCalledAt: readDate(d['lastCalledAt']),
    );
  }

  /// Most recent activity, used for sorting lists.
  DateTime get sortDate =>
      updatedAt ?? createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);

  static Map<String, dynamic> createMap({
    required String name,
    required String phone,
    required String requirement,
    required String assignedTo,
    required String assignedName,
    required String createdBy,
    required bool addedByAdmin,
  }) {
    return {
      'name': name,
      'phone': phone,
      'requirement': requirement,
      'status': LeadStatus.fresh.value,
      'assignedTo': assignedTo,
      'assignedName': assignedName,
      'createdBy': createdBy,
      'addedByAdmin': addedByAdmin,
      'callCount': 0,
      'lastNote': null,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }
}
