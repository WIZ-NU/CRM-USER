import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../services/recording_finder.dart';

enum RecordingWarningAction { cancel, callAnyway, checkAgain }

class RecordingWarningResult {
  const RecordingWarningResult(this.action, {this.dontShowAgain = false});

  final RecordingWarningAction action;
  final bool dontShowAgain;
}

/// Shown before a call when this phone's recording won't be attached
/// automatically. Returns null if the agent dismisses it.
Future<RecordingWarningResult?> showRecordingWarning(
  BuildContext context,
  RecordingSupport support, {
  required Future<bool> Function() requestAllFilesAccess,
}) {
  return showDialog<RecordingWarningResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _RecordingWarningDialog(
      support: support,
      requestAllFilesAccess: requestAllFilesAccess,
    ),
  );
}

class _RecordingWarningDialog extends StatefulWidget {
  const _RecordingWarningDialog({required this.support, required this.requestAllFilesAccess});

  final RecordingSupport support;
  final Future<bool> Function() requestAllFilesAccess;

  @override
  State<_RecordingWarningDialog> createState() => _RecordingWarningDialogState();
}

class _RecordingWarningDialogState extends State<_RecordingWarningDialog> {
  bool _dontShowAgain = false;

  (String, String) get _copy => switch (widget.support) {
        RecordingSupport.noPermission => (
            'Allow access to recordings',
            'The app needs access to audio files to attach your phone\'s call recording. '
                'Without it you\'ll have to attach the recording yourself after the call.',
          ),
        RecordingSupport.hiddenByPhone => (
            'Recordings not visible',
            'The app can\'t see any call recordings yet. Many phones hide them from apps '
                'unless "All files access" is allowed.\n\n'
                'Tap Allow, turn on "Allow access to manage all files" for this app, then '
                'come back.\n\n'
                'Also check that auto call recording is on: Phone app → Settings → Call '
                'recording.',
          ),
        RecordingSupport.notDetected => (
            'Call recording not found',
            'No call recordings were found on this phone, so this call may not get one '
                'attached.\n\n'
                'Turn on automatic recording in the Phone app → Settings → Call recording. '
                'If you just turned it on, this goes away after your first recorded call.\n\n'
                'Some phones (Pixel, Motorola, others using Google\'s Phone app) keep '
                'recordings private. On those you\'ll need to attach the file yourself.',
          ),
        RecordingSupport.unsupported => (
            'Call recording not available',
            'This phone doesn\'t allow apps to use call recordings. You can still make the '
                'call and add your notes afterwards.',
          ),
        RecordingSupport.ready => ('', ''),
      };

  void _close(RecordingWarningAction action) {
    Navigator.of(context).pop(RecordingWarningResult(action, dontShowAgain: _dontShowAgain));
  }

  Future<void> _allowAllFiles() async {
    await widget.requestAllFilesAccess();
    if (mounted) _close(RecordingWarningAction.checkAgain);
  }

  @override
  Widget build(BuildContext context) {
    final (title, message) = _copy;

    return AlertDialog(
      icon: const Icon(Icons.mic_off_outlined),
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message),
            const SizedBox(height: 8),
            CheckboxListTile(
              value: _dontShowAgain,
              onChanged: (v) => setState(() => _dontShowAgain = v ?? false),
              contentPadding: EdgeInsets.zero,
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('Don\'t show this again on this phone'),
            ),
          ],
        ),
      ),
      actionsOverflowButtonSpacing: 4,
      actions: [
        TextButton(
          onPressed: () => _close(RecordingWarningAction.cancel),
          child: const Text('Cancel'),
        ),
        if (widget.support == RecordingSupport.noPermission)
          TextButton(
            onPressed: () {
              openAppSettings();
              _close(RecordingWarningAction.cancel);
            },
            child: const Text('Open settings'),
          ),
        if (widget.support == RecordingSupport.hiddenByPhone)
          TextButton(onPressed: _allowAllFiles, child: const Text('Allow')),
        FilledButton(
          onPressed: () => _close(RecordingWarningAction.callAnyway),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          child: const Text('Call anyway'),
        ),
      ],
    );
  }
}
