import 'package:crm_user/core/core.dart';

import '../services/lead_service.dart';

class LeadProvider extends StreamListNotifier<Lead> {
  LeadProvider({LeadService? service}) : _service = service ?? LeadService();

  final LeadService _service;
  Agent? _agent;

  void bindAgent(Agent? agent) {
    _agent = agent;
    bind(agent?.id);
  }

  @override
  Stream<List<Lead>> watch(String uid) => _service.watchAssigned(uid);

  Lead? byId(String id) {
    for (final l in items) {
      if (l.id == id) return l;
    }
    return null;
  }

  int countFor(LeadStatus status) => items.where((l) => l.status == status).length;

  Future<void> add({
    required String name,
    required String phone,
    required String requirement,
  }) {
    final agent = _agent;
    if (agent == null) throw const AppException('Your session has expired. Sign in again.');
    return _service.create(
      name: name.trim(),
      phone: normalizePhone(phone),
      requirement: requirement.trim(),
      agent: agent,
    );
  }
}
