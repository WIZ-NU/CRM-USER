import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crm_user/core/core.dart';

class LeadService {
  LeadService({FirebaseFirestore? db}) : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _leads => _db.collection(Collections.leads);

  /// Leads assigned to this agent, whether the admin assigned them or the
  /// agent added them. Sorted on the client to avoid a composite index.
  Stream<List<Lead>> watchAssigned(String agentId) {
    return _leads.where('assignedTo', isEqualTo: agentId).snapshots().map((snap) {
      final list = snap.docs.map(Lead.fromDoc).toList();
      list.sort((a, b) => b.sortDate.compareTo(a.sortDate));
      return list;
    });
  }

  Future<void> create({
    required String name,
    required String phone,
    required String requirement,
    required Agent agent,
  }) async {
    // Security rules only let an agent read their own leads, so the
    // duplicate check is scoped to them.
    final existing = await _leads
        .where('assignedTo', isEqualTo: agent.id)
        .where('phone', isEqualTo: phone)
        .limit(1)
        .get();
    if (existing.docs.isNotEmpty) {
      throw AppException(
        'You already have a lead with this number (${existing.docs.first.data()['name']}).',
      );
    }

    await _leads.add(Lead.createMap(
      name: name,
      phone: phone,
      requirement: requirement,
      assignedTo: agent.id,
      assignedName: agent.name,
      createdBy: agent.id,
      addedByAdmin: false,
    ));
  }
}
