import 'dart:async';
import 'dart:io';

import 'package:crm_user/core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/call_log_service.dart';
import '../services/dialer_service.dart';
import '../services/recording_finder.dart';

enum CallPhase { idle, preparing, onCall }

/// A call that has ended and is waiting for the agent's update.
///
/// The update screen opens straight away; [recordingLookup] keeps searching
/// for the phone's recording in the background and the screen attaches it
/// when it arrives.
class FinishedCall {
  const FinishedCall({
    required this.lead,
    required this.startedAt,
    required this.durationSec,
    required this.recordingLookup,
  });

  final Lead lead;
  final DateTime startedAt;
  final int durationSec;
  final Future<File?> recordingLookup;
}

class CallProvider extends ChangeNotifier {
  CallProvider({
    DialerService? dialer,
    RecordingFinder? finder,
    CallLogService? logs,
  })  : _dialer = dialer ?? DialerService(),
        _finder = finder ?? RecordingFinder(),
        _logs = logs ?? CallLogService();

  final DialerService _dialer;
  final RecordingFinder _finder;
  final CallLogService _logs;

  Agent? _agent;
  CallPhase _phase = CallPhase.idle;
  Lead? _activeLead;
  FinishedCall? _finished;

  /// Result of the last thorough check, done in the background.
  RecordingSupport? _support;
  bool _refreshing = false;

  CallPhase get phase => _phase;
  Lead? get activeLead => _activeLead;
  bool get busy => _phase != CallPhase.idle;

  void bindAgent(Agent? agent) {
    final firstBind = agent != null && _agent?.id != agent.id;
    _agent = agent;
    // Warm up the recording check after login, so the first Call tap
    // doesn't have to wait for the storage scan.
    if (firstBind) refreshRecordingSupport();
  }

  // ------------------------------------------------------- recording check

  static const _hideWarningKey = 'hide_recording_warning';
  final _prefs = SharedPreferencesAsync();

  /// Thorough check in the background. Never shows a permission prompt.
  Future<void> refreshRecordingSupport() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      _support = await _finder
          .checkSupport(requestPermission: false)
          .timeout(const Duration(seconds: 20));
      debugPrint('CRM: background recording check = ${_support?.name}');
    } catch (e) {
      debugPrint('CRM: background recording check failed: $e');
    } finally {
      _refreshing = false;
    }
  }

  /// Used when Call is tapped. Instant when the background check already
  /// said "ready"; otherwise a quick look (permission + known folders) that
  /// is capped at a few seconds. [thorough] is used right after the agent
  /// grants "All files access", when a full search is worth the wait.
  Future<RecordingSupport> supportForCall(Lead lead, {bool thorough = false}) async {
    if (_support == RecordingSupport.ready) return RecordingSupport.ready;

    _activeLead = lead;
    _phase = CallPhase.preparing;
    notifyListeners();
    try {
      final quick = await _finder.checkSupport(thorough: thorough).timeout(
            Duration(seconds: thorough ? 8 : 3),
            onTimeout: () => _support ?? RecordingSupport.notDetected,
          );
      debugPrint('CRM: quick recording check = ${quick.name}');

      if (quick == RecordingSupport.ready) {
        _support = quick;
        return quick;
      }
      // Permission problems are only known for sure from the quick check.
      if (quick == RecordingSupport.noPermission) return quick;
      // The background check may have found a folder the quick one can't.
      return _support ?? quick;
    } catch (e) {
      debugPrint('CRM: quick recording check failed: $e');
      return _support ?? RecordingSupport.notDetected;
    } finally {
      _phase = CallPhase.idle;
      _activeLead = null;
      notifyListeners();
      // Permission may have just been granted; update the cached result.
      unawaited(refreshRecordingSupport());
    }
  }

  Future<bool> isRecordingWarningHidden() async {
    try {
      return await _prefs.getBool(_hideWarningKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> hideRecordingWarning() async {
    try {
      await _prefs.setBool(_hideWarningKey, true);
    } catch (_) {
      // Not critical; the warning just shows again next time.
    }
  }

  // -------------------------------------------------------------- calling

  /// Dials the lead and waits for the call to end. The result is parked in
  /// [takeFinished] so the home shell can open the update screen even if the
  /// widget that started the call has been rebuilt meanwhile.
  Future<void> callLead(Lead lead) async {
    if (busy) throw const AppException('Finish the current call first.');

    _activeLead = lead;
    _phase = CallPhase.onCall;
    notifyListeners();

    try {
      final session = await _dialer.call(lead.phone);

      // Don't make the agent wait for the file: open the update screen now
      // and let it pick the recording up when the search finishes.
      final lookup = _finder
          .findFor(callStart: session.startedAt, phone: lead.phone)
          .catchError((Object e) {
        debugPrint('CRM: recording search failed: $e');
        return null;
      });
      unawaited(lookup.then((file) {
        debugPrint('CRM: recording ${file == null ? 'not found' : 'found: ${file.path}'}');
        if (file != null) _support = RecordingSupport.ready;
      }));

      _finished = FinishedCall(
        lead: lead,
        startedAt: session.startedAt,
        durationSec: session.durationSec,
        recordingLookup: lookup,
      );
    } finally {
      _phase = CallPhase.idle;
      _activeLead = null;
      notifyListeners();
    }
  }

  /// One more look for the recording, e.g. when the dialer saved it late.
  Future<File?> findRecording(FinishedCall call) {
    return _finder.findFor(callStart: call.startedAt, phone: call.lead.phone, attempts: 1);
  }

  Future<List<RecordingFile>> recentRecordings() => _finder.recent(deep: true);

  Future<bool> hasAllFilesAccess() => _finder.hasAllFilesAccess();

  Future<bool> requestAllFilesAccess() async {
    final granted = await _finder.requestAllFilesAccess();
    _support = null;
    return granted;
  }

  FinishedCall? takeFinished() {
    final f = _finished;
    _finished = null;
    return f;
  }

  Future<void> submitUpdate({
    required FinishedCall call,
    required LeadStatus status,
    required String note,
    File? recording,
    void Function(double progress)? onProgress,
  }) {
    final agent = _agent;
    if (agent == null) throw const AppException('Your session has expired. Sign in again.');
    return _logs.submit(
      lead: call.lead,
      agent: agent,
      status: status,
      note: note.trim(),
      durationSec: call.durationSec,
      calledAt: call.startedAt,
      recording: recording,
      onProgress: onProgress,
    );
  }
}
