import 'package:crm_user/core/core.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../providers/call_provider.dart';
import '../services/recording_finder.dart';
import 'recording_warning_dialog.dart';

/// Starts a direct call to [lead].
///
/// Before dialing it checks whether this phone's call recording can be picked
/// up and warns the agent if not. When the call ends, HomeShell opens the
/// update screen; here we only report problems with placing the call.
Future<void> startCall(BuildContext context, Lead lead) async {
  final calls = context.read<CallProvider>();
  if (calls.busy) return;

  // Grab these now. The button that started this can be rebuilt or removed
  // while permission dialogs are open, so dialogs and snackbars go through
  // the navigator and messenger, which stay alive for the whole app.
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  debugPrint('CRM: call tapped for ${lead.phone}');

  // Check recording first. If the agent grants "All files access" from the
  // dialog, check once more before dialing.
  for (var round = 0; round < 2; round++) {
    final support = await calls.supportForCall(lead, thorough: round > 0);
    if (support == RecordingSupport.ready || await calls.isRecordingWarningHidden()) break;
    if (!navigator.mounted) {
      debugPrint('CRM: navigator gone, call aborted');
      return;
    }

    final answer = await showRecordingWarning(
      navigator.context,
      support,
      requestAllFilesAccess: calls.requestAllFilesAccess,
    );
    debugPrint('CRM: warning answer = ${answer?.action.name}');
    if (answer == null || answer.action == RecordingWarningAction.cancel) return;
    if (answer.dontShowAgain) await calls.hideRecordingWarning();
    if (answer.action == RecordingWarningAction.callAnyway) break;
    // checkAgain: loop
  }

  try {
    debugPrint('CRM: dialing');
    await calls.callLead(lead);
  } catch (e) {
    debugPrint('CRM: call failed: $e');
    final message = describeError(e);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFFB42318),
        action: message.contains('App settings')
            ? SnackBarAction(label: 'Settings', textColor: Colors.white, onPressed: openAppSettings)
            : null,
      ));
  }
}

class CallButton extends StatelessWidget {
  const CallButton({super.key, required this.lead, this.expanded = false});

  final Lead lead;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final calls = context.watch<CallProvider>();
    final thisLead = calls.activeLead?.id == lead.id;
    final onPressed = calls.busy ? null : () => startCall(context, lead);

    if (expanded) {
      return FilledButton.icon(
        onPressed: onPressed,
        icon: thisLead
            ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.call),
        label: Text(
          !thisLead
              ? 'Call ${displayPhone(lead.phone)}'
              : calls.phase == CallPhase.preparing
                  ? 'Calling…'
                  : 'On call…',
        ),
      );
    }

    return IconButton.filledTonal(
      tooltip: 'Call',
      onPressed: onPressed,
      icon: thisLead
          ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.call, size: 20),
    );
  }
}
