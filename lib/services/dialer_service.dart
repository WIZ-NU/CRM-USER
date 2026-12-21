import 'dart:async';

import 'package:crm_user/core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_phone_direct_caller/flutter_phone_direct_caller.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:phone_state/phone_state.dart';

class CallSession {
  const CallSession({required this.startedAt, required this.endedAt, required this.durationSec});

  final DateTime startedAt;
  final DateTime endedAt;
  final int durationSec;
}

/// Places a direct call and completes once the phone goes back to idle.
///
/// Android only reports OFFHOOK for outgoing calls (no "answered" event for
/// normal apps), so the duration includes ringing time.
class DialerService {
  /// If the phone never goes off-hook (SIM picker dismissed, call blocked)
  /// we stop waiting after this long.
  static const _noCallTimeout = Duration(seconds: 45);

  Future<void> ensurePermission() async {
    final status = await Permission.phone.request();
    debugPrint('CRM: phone permission = ${status.name}');
    if (status.isGranted) return;
    if (status.isPermanentlyDenied) {
      throw const AppException(
        'Phone permission is turned off. Enable it in App settings to call from the app.',
      );
    }
    throw const AppException('Phone permission is needed to call from the app.');
  }

  Future<CallSession> call(String phone) async {
    await ensurePermission();

    final done = Completer<CallSession>();
    final requestedAt = DateTime.now();
    DateTime? offHookAt;
    Timer? noCallTimer;

    final sub = PhoneState.stream.listen(
      (state) {
        if (done.isCompleted) return;
        debugPrint('CRM: phone state = ${state.status.name}');
        switch (state.status) {
          case PhoneStateStatus.CALL_STARTED:
            offHookAt ??= DateTime.now();
            noCallTimer?.cancel();
          case PhoneStateStatus.CALL_ENDED:
            final start = offHookAt;
            if (start == null) return;
            final end = DateTime.now();
            final reported = state.duration?.inSeconds ?? 0;
            done.complete(CallSession(
              startedAt: start,
              endedAt: end,
              durationSec: reported > 0 ? reported : end.difference(start).inSeconds,
            ));
          default:
            break;
        }
      },
      onError: (Object _) {
        if (!done.isCompleted) {
          done.completeError(const AppException('Lost track of the call. Update the lead manually.'));
        }
      },
    );

    try {
      final placed = await FlutterPhoneDirectCaller.callNumber(phone);
      debugPrint('CRM: callNumber returned $placed');
      if (placed != true) {
        throw const AppException('Could not start the call.');
      }

      noCallTimer = Timer(_noCallTimeout, () {
        if (offHookAt == null && !done.isCompleted) {
          done.completeError(const AppException('The call was not placed.'));
        }
      });

      final session = await done.future;
      // Guard against clocks drifting or events arriving out of order.
      return session.startedAt.isBefore(requestedAt)
          ? CallSession(startedAt: requestedAt, endedAt: session.endedAt, durationSec: session.durationSec)
          : session;
    } finally {
      noCallTimer?.cancel();
      await sub.cancel();
    }
  }
}
