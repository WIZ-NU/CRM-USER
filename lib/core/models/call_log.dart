import 'package:cloud_firestore/cloud_firestore.dart';

import '../utils/formatters.dart';
import 'lead_status.dart';

/// One finished call and the update the agent posted after it.
class CallLog {
  const CallLog({
    required this.id,
    required this.leadId,
    required this.leadName,
    required this.leadPhone,
    required this.agentId,
    required this.agentName,
    required this.status,
    required this.note,
    required this.durationSec,
    this.recordingExt,
    this.recordingChunks = 0,
    this.recordingBytes = 0,
    this.calledAt,
    this.verified = false,
    this.verifiedAt,
    this.adminRemark,
  });

  final String id;
  final String leadId;
  final String leadName;
  final String leadPhone;
  final String agentId;
  final String agentName;
  final LeadStatus status;
  final String note;
  final int durationSec;

  /// Recordings live in Firestore at `recordings/{callId}/chunks/*`.
  final String? recordingExt;
  final int recordingChunks;
  final int recordingBytes;
  final DateTime? calledAt;
  final bool verified;
  final DateTime? verifiedAt;
  final String? adminRemark;

  bool get hasRecording => recordingChunks > 0;

  factory CallLog.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return CallLog(
      id: doc.id,
      leadId: (d['leadId'] as String?) ?? '',
      leadName: (d['leadName'] as String?) ?? '',
      leadPhone: (d['leadPhone'] as String?) ?? '',
      agentId: (d['agentId'] as String?) ?? '',
      agentName: (d['agentName'] as String?) ?? '',
      status: LeadStatus.parse(d['status']),
      note: (d['note'] as String?) ?? '',
      durationSec: (d['durationSec'] as num?)?.toInt() ?? 0,
      recordingExt: d['recordingExt'] as String?,
      recordingChunks: (d['recordingChunks'] as num?)?.toInt() ?? 0,
      recordingBytes: (d['recordingBytes'] as num?)?.toInt() ?? 0,
      calledAt: readDate(d['calledAt']),
      verified: (d['verified'] as bool?) ?? false,
      verifiedAt: readDate(d['verifiedAt']),
      adminRemark: d['adminRemark'] as String?,
    );
  }
}
