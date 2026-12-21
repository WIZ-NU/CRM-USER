import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../utils/app_exception.dart';
import '../utils/formatters.dart';

/// Compact player for a call recording.
///
/// [RecordingPlayer.file] plays a local file. [RecordingPlayer.lazy] gets the
/// file only on the first tap (e.g. downloading it from Firestore), so a
/// long list doesn't download every recording up front.
class RecordingPlayer extends StatefulWidget {
  RecordingPlayer.file(String path, {super.key})
      : sourceKey = path,
        resolve = (() async => path);

  const RecordingPlayer.lazy({super.key, required this.sourceKey, required this.resolve});

  /// Identifies the recording; the player resets when it changes.
  final String sourceKey;

  /// Returns a local file path to play.
  final Future<String> Function() resolve;

  @override
  State<RecordingPlayer> createState() => _RecordingPlayerState();
}

class _RecordingPlayerState extends State<RecordingPlayer> {
  final _player = AudioPlayer();
  final _subs = <StreamSubscription<dynamic>>[];

  PlayerState _state = PlayerState.stopped;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _loaded = false;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _subs
      ..add(_player.onPlayerStateChanged.listen((s) => _set(() => _state = s)))
      ..add(_player.onDurationChanged.listen((d) => _set(() => _duration = d)))
      ..add(_player.onPositionChanged.listen((p) => _set(() => _position = p)))
      ..add(_player.onPlayerComplete.listen((_) => _set(() => _position = Duration.zero)));
  }

  @override
  void didUpdateWidget(covariant RecordingPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sourceKey != widget.sourceKey) {
      _player.stop();
      _loaded = false;
      _position = Duration.zero;
      _duration = Duration.zero;
      _error = null;
    }
  }

  void _set(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  Future<void> _toggle() async {
    if (_state == PlayerState.playing) {
      await _player.pause();
      return;
    }

    if (!_loaded) {
      _set(() {
        _loading = true;
        _error = null;
      });
      try {
        final path = await widget.resolve();
        await _player.setSource(DeviceFileSource(path));
        _loaded = true;
      } catch (e) {
        _set(() {
          _loading = false;
          _error = e is AppException ? e.message : 'Could not load this recording';
        });
        return;
      }
      _set(() => _loading = false);
    }

    try {
      await _player.resume();
    } catch (_) {
      _set(() => _error = 'Could not play this recording');
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final max = _duration.inMilliseconds.toDouble();
    final value = _position.inMilliseconds.clamp(0, max > 0 ? max : 0).toDouble();

    return Container(
      padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 40,
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.all(11),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : IconButton(
                    icon: Icon(_state == PlayerState.playing ? Icons.pause : Icons.play_arrow),
                    color: scheme.primary,
                    onPressed: _toggle,
                  ),
          ),
          Expanded(
            child: _error != null
                ? Text(_error!, style: TextStyle(color: scheme.error, fontSize: 13))
                : SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 2,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                      overlayShape: SliderComponentShape.noOverlay,
                    ),
                    child: Slider(
                      value: value,
                      max: max > 0 ? max : 1,
                      onChanged: max > 0
                          ? (v) => _player.seek(Duration(milliseconds: v.round()))
                          : null,
                    ),
                  ),
          ),
          const SizedBox(width: 8),
          Text(
            _loading
                ? 'Loading…'
                : _duration == Duration.zero
                    ? 'Recording'
                    : '${formatClock(_position)} / ${formatClock(_duration)}',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
