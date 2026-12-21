import 'dart:io';

import 'package:crm_user/core/core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/call_provider.dart';
import '../../widgets/recording_picker_sheet.dart';

class CallUpdateScreen extends StatefulWidget {
  const CallUpdateScreen({super.key, required this.call});

  final FinishedCall call;

  @override
  State<CallUpdateScreen> createState() => _CallUpdateScreenState();
}

class _CallUpdateScreenState extends State<CallUpdateScreen> {
  final _formKey = GlobalKey<FormState>();
  final _note = TextEditingController();

  late LeadStatus? _status =
      LeadStatus.afterCall.contains(widget.call.lead.status) ? widget.call.lead.status : null;
  File? _recording;
  bool _autoAttached = false;

  /// True until the background search for the phone's recording finishes.
  bool _lookingUp = true;

  /// Once the agent picks or removes a file, a late search result must not
  /// overwrite their choice.
  bool _agentChose = false;

  bool _busy = false;
  bool _waitingForRecording = false;
  bool _searching = false;
  double? _progress;

  @override
  void initState() {
    super.initState();
    widget.call.recordingLookup.then((file) {
      if (!mounted) return;
      setState(() {
        _lookingUp = false;
        if (file != null && _recording == null && !_agentChose) {
          _recording = file;
          _autoAttached = true;
        }
      });
    });
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _chooseRecording() async {
    final file = await showRecordingPicker(context, callStart: widget.call.startedAt);
    if (file == null || !mounted) return;
    setState(() {
      _recording = file;
      _autoAttached = false;
      _agentChose = true;
    });
  }

  /// Some dialers save the file a while after the call drops.
  Future<void> _searchAgain() async {
    setState(() => _searching = true);
    try {
      final file = await context.read<CallProvider>().findRecording(widget.call);
      if (!mounted) return;
      if (file == null) {
        showSnack(context, 'Still no recording for this call. Choose it from the list.');
        return;
      }
      setState(() {
        _recording = file;
        _autoAttached = true;
      });
    } catch (e) {
      if (mounted) showSnack(context, describeError(e), error: true);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    // Agent was quicker than the search: give it the remaining few seconds.
    if (_recording == null && _lookingUp && !_agentChose) {
      setState(() => _waitingForRecording = true);
      await widget.call.recordingLookup;
      if (!mounted) return;
      setState(() => _waitingForRecording = false);
    }

    if (_recording == null) {
      final ok = await confirmDialog(
        context,
        title: 'Save without recording?',
        message: 'Your admin won\'t be able to listen to this call.',
        confirmLabel: 'Save anyway',
      );
      if (!ok || !mounted) return;
    }

    setState(() {
      _busy = true;
      _progress = null;
    });
    try {
      await context.read<CallProvider>().submitUpdate(
            call: widget.call,
            status: _status!,
            note: _note.text,
            recording: _recording,
            onProgress: (p) {
              if (mounted) setState(() => _progress = p);
            },
          );
      if (!mounted) return;
      showSnack(context, '${widget.call.lead.name} updated');
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showSnack(context, describeError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmDiscard() async {
    if (_busy) return;
    final ok = await confirmDialog(
      context,
      title: 'Discard this update?',
      message: 'The call won\'t be logged and the lead status stays as it is.',
      confirmLabel: 'Discard',
      destructive: true,
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final call = widget.call;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Update lead'),
          leading: IconButton(
            tooltip: 'Discard',
            icon: const Icon(Icons.close),
            onPressed: _confirmDiscard,
          ),
        ),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  title: Text(call.lead.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    '${displayPhone(call.lead.phone)}\n'
                    'Called ${formatWhen(call.startedAt)} · ${formatDuration(call.durationSec)}',
                  ),
                  isThreeLine: true,
                  trailing: StatusChip(call.lead.status),
                ),
              ),
              const SectionLabel('Recording'),
              if (_recording != null) ...[
                RecordingPlayer.file(_recording!.path, key: ValueKey(_recording!.path)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(_autoAttached ? Icons.auto_awesome_outlined : Icons.attach_file,
                        size: 16, color: muted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _autoAttached
                            ? 'Picked up from your phone\'s call recorder'
                            : _recording!.uri.pathSegments.last,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                    ),
                    TextButton(onPressed: _busy ? null : _chooseRecording, child: const Text('Change')),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                                _recording = null;
                                _agentChose = true;
                              }),
                      child: const Text('Remove'),
                    ),
                  ],
                ),
              ] else if (_lookingUp && !_agentChose)
                _FindingRecording(onChoose: _busy ? null : _chooseRecording)
              else
                _NoRecording(
                  searching: _searching,
                  onSearch: _busy || _searching ? null : _searchAgain,
                  onChoose: _busy ? null : _chooseRecording,
                ),
              const SectionLabel('Where does this lead stand?'),
              FormField<LeadStatus>(
                initialValue: _status,
                validator: (v) => v == null ? 'Pick a status for this lead' : null,
                builder: (field) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final s in LeadStatus.afterCall)
                          ChoiceChip(
                            label: Text(s.label),
                            selected: field.value == s,
                            showCheckmark: false,
                            selectedColor: s.color.withValues(alpha: 0.15),
                            labelStyle: TextStyle(
                              color: field.value == s ? s.color : null,
                              fontWeight: field.value == s ? FontWeight.w600 : null,
                            ),
                            onSelected: _busy
                                ? null
                                : (_) {
                                    field.didChange(s);
                                    setState(() => _status = s);
                                  },
                          ),
                      ],
                    ),
                    if (field.hasError)
                      Padding(
                        padding: const EdgeInsets.only(top: 6, left: 4),
                        child: Text(
                          field.errorText!,
                          style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12),
                        ),
                      ),
                  ],
                ),
              ),
              const SectionLabel('Call notes'),
              AppTextField(
                controller: _note,
                label: 'What was discussed?',
                hint: 'e.g. Interested, wants a site visit on Saturday',
                maxLines: 4,
                maxLength: 500,
                enabled: !_busy,
                textCapitalization: TextCapitalization.sentences,
                keyboardType: TextInputType.multiline,
                textInputAction: TextInputAction.newline,
                validator: Validators.callNote,
              ),
              const SizedBox(height: 20),
              if (_busy && _recording != null) ...[
                LinearProgressIndicator(value: _progress),
                const SizedBox(height: 6),
                Text(
                  _progress == null
                      ? 'Preparing upload…'
                      : 'Uploading recording ${(_progress! * 100).round()}%',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                const SizedBox(height: 12),
              ],
              if (_waitingForRecording) ...[
                Text(
                  'Attaching the call recording…',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                const SizedBox(height: 8),
              ],
              LoadingButton(
                label: 'Save update',
                loading: _busy || _waitingForRecording,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FindingRecording extends StatelessWidget {
  const _FindingRecording({required this.onChoose});

  final VoidCallback? onChoose;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Attaching the call recording…',
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
          ),
          TextButton(onPressed: onChoose, child: const Text('Choose')),
        ],
      ),
    );
  }
}

class _NoRecording extends StatelessWidget {
  const _NoRecording({required this.searching, required this.onSearch, required this.onChoose});

  final bool searching;
  final VoidCallback? onSearch;
  final VoidCallback? onChoose;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFFED7AA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Recording not attached yet', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(
            'Your phone may still be saving it. Search again, or choose it from your '
            'recent call recordings.',
            style: TextStyle(fontSize: 13, color: muted),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onSearch,
                  icon: searching
                      ? const SizedBox.square(
                          dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.search, size: 18),
                  label: const Text('Search again'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onChoose,
                  icon: const Icon(Icons.library_music_outlined, size: 18),
                  label: const Text('Choose'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
