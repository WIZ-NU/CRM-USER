import 'dart:io';

import 'package:crm_user/core/core.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/call_provider.dart';
import '../services/recording_finder.dart';

/// Lets the agent choose a recording. It lists the phone's recent call
/// recordings first (read straight from disk, so no file-picker copy step),
/// with "Browse files" as a fallback.
Future<File?> showRecordingPicker(BuildContext context, {required DateTime callStart}) {
  return showModalBottomSheet<File>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => _RecordingPickerSheet(callStart: callStart),
  );
}

class _RecordingPickerSheet extends StatefulWidget {
  const _RecordingPickerSheet({required this.callStart});

  final DateTime callStart;

  @override
  State<_RecordingPickerSheet> createState() => _RecordingPickerSheetState();
}

class _RecordingPickerSheetState extends State<_RecordingPickerSheet> {
  late Future<_SheetData> _data;
  bool _browsing = false;

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  Future<_SheetData> _load() async {
    final calls = context.read<CallProvider>();
    final files = await calls.recentRecordings();
    final allFiles = await calls.hasAllFilesAccess();
    return _SheetData(files, allFiles);
  }

  void _reload() => setState(() => _data = _load());

  Future<void> _allowAllFiles() async {
    await context.read<CallProvider>().requestAllFilesAccess();
    if (mounted) _reload();
  }

  Future<void> _browse() async {
    setState(() => _browsing = true);
    try {
      // FileType.any opens the system document picker, which copes better
      // with recorder folders than the audio-only picker.
      final picked = await FilePicker.pickFile(
        type: FileType.any,
        dialogTitle: 'Select the call recording',
      );
      if (picked == null || !mounted) return;

      final path = picked.path;
      if (path == null || !File(path).existsSync()) {
        showSnack(context, _openFailed, error: true);
        return;
      }
      if (!RecordingFinder.isAudio(path)) {
        showSnack(context, 'Pick an audio file (m4a, mp3, amr, aac, wav…)', error: true);
        return;
      }
      Navigator.of(context).pop(File(path));
    } catch (_) {
      if (mounted) showSnack(context, _openFailed, error: true);
    } finally {
      if (mounted) setState(() => _browsing = false);
    }
  }

  static const _openFailed =
      'That file couldn\'t be opened. Open it from its folder instead of "Recent", '
      'or choose it from the list.';

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text('Call recordings', style: Theme.of(context).textTheme.titleMedium),
                ),
                IconButton(tooltip: 'Refresh', onPressed: _reload, icon: const Icon(Icons.refresh)),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<_SheetData>(
              future: _data,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 12),
                        Text('Looking for recordings on this phone…'),
                      ],
                    ),
                  );
                }
                final data = snap.data;
                if (data == null || data.files.isEmpty) {
                  return _Empty(
                    showAllFilesButton: data != null && !data.allFilesAccess,
                    onAllowAllFiles: _allowAllFiles,
                  );
                }
                return ListView.separated(
                  controller: scroll,
                  itemCount: data.files.length,
                  separatorBuilder: (_, _) => const Divider(indent: 16, endIndent: 16),
                  itemBuilder: (context, i) => _RecordingTile(
                    recording: data.files[i],
                    likelyThisCall: !data.files[i].modified
                        .isBefore(widget.callStart.subtract(const Duration(seconds: 30))),
                    onTap: () => Navigator.of(context).pop(data.files[i].file),
                  ),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: OutlinedButton.icon(
                onPressed: _browsing ? null : _browse,
                icon: const Icon(Icons.folder_open_outlined, size: 18),
                label: const Text('Browse other files'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetData {
  const _SheetData(this.files, this.allFilesAccess);

  final List<RecordingFile> files;
  final bool allFilesAccess;
}

class _RecordingTile extends StatelessWidget {
  const _RecordingTile({required this.recording, required this.likelyThisCall, required this.onTap});

  final RecordingFile recording;
  final bool likelyThisCall;
  final VoidCallback onTap;

  String get _size {
    final kb = recording.size / 1024;
    return kb < 1024 ? '${kb.round()} KB' : '${(kb / 1024).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return ListTile(
      leading: const Icon(Icons.graphic_eq),
      title: Text(recording.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${formatWhen(recording.modified)} · $_size\n${recording.folder}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, color: muted),
      ),
      isThreeLine: true,
      trailing: likelyThisCall
          ? Text(
              'This call',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.primary,
              ),
            )
          : null,
      onTap: onTap,
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.showAllFilesButton, required this.onAllowAllFiles});

  final bool showAllFilesButton;
  final VoidCallback onAllowAllFiles;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Icon(Icons.mic_off_outlined, size: 36, color: muted),
        const SizedBox(height: 12),
        const Text(
          'No recordings from the last 3 days are visible to the app',
          textAlign: TextAlign.center,
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Text(
          showAllFilesButton
              ? 'Many phones hide call recordings from apps. Allow "All files access" '
                  'for this app and the list will fill in.'
              : 'Check that auto call recording is on in your Phone app settings, or browse '
                  'to the file yourself.',
          textAlign: TextAlign.center,
          style: TextStyle(color: muted),
        ),
        if (showAllFilesButton) ...[
          const SizedBox(height: 16),
          Center(
            child: FilledButton(
              onPressed: onAllowAllFiles,
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              child: const Text('Allow all files access'),
            ),
          ),
        ],
      ],
    );
  }
}
