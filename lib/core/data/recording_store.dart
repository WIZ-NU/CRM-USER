import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:path_provider/path_provider.dart';

import '../collections.dart';
import '../models/call_log.dart';
import '../utils/app_exception.dart';

/// Keeps call recordings in Firestore instead of Firebase Storage, so the
/// project runs on the free Spark plan.
///
/// A Firestore document can hold at most 1 MiB, so each file is split into
/// ~750 KB pieces stored as raw bytes:
///
///   recordings/{callId}/chunks/000  { i: 0, agentId, data: <bytes> }
///   recordings/{callId}/chunks/001  { i: 1, agentId, data: <bytes> }
///
/// The call log document records the extension and the number of chunks.
class RecordingStore {
  RecordingStore({FirebaseFirestore? db}) : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  static const chunkSize = 750 * 1024;
  static const maxBytes = 10 * 1024 * 1024;
  static const _writeTimeout = Duration(seconds: 60);

  CollectionReference<Map<String, dynamic>> _chunks(String recordingId) =>
      _db.collection(Collections.recordings).doc(recordingId).collection('chunks');

  String _chunkId(int i) => i.toString().padLeft(3, '0');

  /// Uploads [file] in chunks and returns how many were written. If any
  /// chunk fails, the ones already written are removed.
  Future<int> upload({
    required String recordingId,
    required String agentId,
    required File file,
    void Function(double progress)? onProgress,
  }) async {
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) throw const AppException('The recording file is empty.');
    if (bytes.length > maxBytes) {
      throw const AppException('Recording is larger than 10 MB and can\'t be uploaded.');
    }

    final count = (bytes.length / chunkSize).ceil();
    final col = _chunks(recordingId);
    var written = 0;
    try {
      for (var i = 0; i < count; i++) {
        final start = i * chunkSize;
        final end = (start + chunkSize < bytes.length) ? start + chunkSize : bytes.length;
        await col.doc(_chunkId(i)).set({
          'i': i,
          'agentId': agentId,
          'data': Blob(Uint8List.sublistView(bytes, start, end)),
        }).timeout(_writeTimeout);
        written++;
        onProgress?.call(written / count);
      }
    } on TimeoutException {
      discard(recordingId, written + 1);
      throw const AppException('Upload is taking too long. Check your internet and try again.');
    } catch (_) {
      discard(recordingId, written + 1);
      rethrow;
    }
    return count;
  }

  /// Best-effort cleanup. Not awaited: if the phone is offline, Firestore
  /// queues the deletes and sends them later.
  void discard(String recordingId, int chunkCount) {
    final col = _chunks(recordingId);
    for (var i = 0; i < chunkCount; i++) {
      col.doc(_chunkId(i)).delete().ignore();
    }
  }

  /// Downloads a call's recording into the temp folder and returns the file
  /// path. Already-downloaded files are reused.
  Future<String> download(CallLog call) async {
    if (!call.hasRecording) throw const AppException('This call has no recording.');

    final ext = call.recordingExt ?? 'm4a';
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/rec_${call.id}.$ext');
    if (await file.exists() && await file.length() > 0) return file.path;

    // Filtering on agentId lets the security rules confirm the agent owns
    // these chunks; admins pass the same filter.
    final snap = await _chunks(call.id).where('agentId', isEqualTo: call.agentId).get();
    if (snap.docs.length != call.recordingChunks) {
      throw const AppException('This recording is incomplete or was removed.');
    }

    final parts = snap.docs.map((d) => d.data()).toList()
      ..sort((a, b) => (a['i'] as num).compareTo(b['i'] as num));

    final pieces = <Uint8List>[];
    var total = 0;
    for (final p in parts) {
      final blob = p['data'];
      if (blob is! Blob) throw const AppException('This recording is damaged.');
      pieces.add(blob.bytes);
      total += blob.bytes.length;
    }

    final out = Uint8List(total);
    var offset = 0;
    for (final piece in pieces) {
      out.setRange(offset, offset + piece.length, piece);
      offset += piece.length;
    }

    // Write to a temp name first so a half-written file is never reused.
    final partial = File('${file.path}.part');
    await partial.writeAsBytes(out, flush: true);
    await partial.rename(file.path);
    return file.path;
  }
}
