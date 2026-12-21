import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crm_user/core/core.dart';

class CallLogService {
  CallLogService({FirebaseFirestore? db, RecordingStore? recordings})
      : _db = db ?? FirebaseFirestore.instance,
        _recordings = recordings ?? RecordingStore();

  final FirebaseFirestore _db;
  final RecordingStore _recordings;

  Stream<List<CallLog>> watchMine(String agentId) {
    return _db
        .collection(Collections.calls)
        .where('agentId', isEqualTo: agentId)
        .snapshots()
        .map((snap) {
      final list = snap.docs.map(CallLog.fromDoc).toList();
      final epoch = DateTime.fromMillisecondsSinceEpoch(0);
      list.sort((a, b) => (b.calledAt ?? epoch).compareTo(a.calledAt ?? epoch));
      return list;
    });
  }

  /// Uploads the recording (if any) into Firestore, then writes the call log
  /// and the lead update in one batch. If the batch fails the uploaded
  /// chunks are removed.
  Future<void> submit({
    required Lead lead,
    required Agent agent,
    required LeadStatus status,
    required String note,
    required int durationSec,
    required DateTime calledAt,
    File? recording,
    void Function(double progress)? onProgress,
  }) async {
    final callRef = _db.collection(Collections.calls).doc();
    var chunks = 0;
    var bytes = 0;
    String? ext;

    if (recording != null) {
      if (!await recording.exists()) {
        throw const AppException('The recording file is no longer available. Attach it again.');
      }
      ext = _extension(recording.path);
      bytes = await recording.length();
      chunks = await _recordings.upload(
        recordingId: callRef.id,
        agentId: agent.id,
        file: recording,
        onProgress: onProgress,
      );
    }

    final batch = _db.batch()
      ..set(callRef, {
        'leadId': lead.id,
        'leadName': lead.name,
        'leadPhone': lead.phone,
        'agentId': agent.id,
        'agentName': agent.name,
        'status': status.value,
        'note': note,
        'durationSec': durationSec,
        'recordingExt': ext,
        'recordingChunks': chunks,
        'recordingBytes': bytes,
        'calledAt': Timestamp.fromDate(calledAt),
        'createdAt': FieldValue.serverTimestamp(),
        'verified': false,
      })
      ..update(_db.collection(Collections.leads).doc(lead.id), {
        'status': status.value,
        'lastNote': note,
        'lastCalledAt': Timestamp.fromDate(calledAt),
        'callCount': FieldValue.increment(1),
        'updatedAt': FieldValue.serverTimestamp(),
      });

    try {
      await batch.commit();
    } catch (_) {
      if (chunks > 0) _recordings.discard(callRef.id, chunks);
      rethrow;
    }
  }

  String _extension(String path) {
    final name = path.split(Platform.pathSeparator).last;
    final dot = name.lastIndexOf('.');
    return dot == -1 ? 'm4a' : name.substring(dot + 1).toLowerCase();
  }
}
