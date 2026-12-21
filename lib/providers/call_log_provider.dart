import 'package:crm_user/core/core.dart';

import '../services/call_log_service.dart';

/// The agent's own call history. Also drives the dashboard numbers.
class CallLogProvider extends StreamListNotifier<CallLog> {
  CallLogProvider({CallLogService? service}) : _service = service ?? CallLogService();

  final CallLogService _service;

  @override
  Stream<List<CallLog>> watch(String uid) => _service.watchMine(uid);

  int get totalCalls => items.length;

  /// Calls that actually ran for a few seconds, i.e. likely spoken to.
  int get connectedCalls => items.where((c) => c.durationSec >= 10).length;

  int get talkTimeSec => items.fold(0, (sum, c) => sum + c.durationSec);

  int get todayCalls {
    final now = DateTime.now();
    return items.where((c) {
      final d = c.calledAt;
      return d != null && d.year == now.year && d.month == now.month && d.day == now.day;
    }).length;
  }

  List<CallLog> forLead(String leadId) => items.where((c) => c.leadId == leadId).toList();
}
