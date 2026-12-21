import 'dart:io';

import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What we know about this phone's call recording before a call.
enum RecordingSupport {
  /// Call recordings were found on the phone.
  ready,

  /// The app isn't allowed to read audio files.
  noPermission,

  /// Nothing visible yet. Many phones hide call recordings from apps
  /// (a `.nomedia` file in the folder) unless "All files access" is allowed.
  hiddenByPhone,

  /// All access granted and still nothing: auto-record is off, or the dialer
  /// keeps recordings private (Google Phone on Pixel/Motorola/Nokia).
  notDetected,

  /// iOS doesn't allow call recording at all.
  unsupported,
}

class RecordingFile {
  const RecordingFile({required this.file, required this.modified, required this.size});

  final File file;
  final DateTime modified;
  final int size;

  String get name => file.uri.pathSegments.last;

  String get folder => file.parent.path.replaceFirst('${RecordingFinder.root}/', '');
}

/// Finds the recording that the phone's own dialer saved for a call.
///
/// Since Android 10 a regular app cannot capture call audio, so in-app
/// recording would only give silence. Instead we pick up the file the
/// built-in call recorder writes. Lookup order:
///
/// 1. Known vendor folders, folders this phone used before, and any folder
///    with "call" in its name.
/// 2. If that finds nothing, a scan of the whole storage for audio files
///    written during the call. Whichever folder that turns up is remembered,
///    so the next call goes straight to it.
class RecordingFinder {
  static const root = '/storage/emulated/0';

  static const _knownFolders = [
    'Recordings/Call', // Samsung One UI 4+, Realme UI 3+
    'Call', // older Samsung
    'MIUI/sound_recorder/call_rec', // Xiaomi / Redmi / Poco
    'Music/Recordings/Call Recordings', // Oppo, Realme, OnePlus (ColorOS)
    'Recordings/Call Recordings',
    'Record/Call', // Vivo
    'Recordings/Record/Call', // Vivo (newer)
    'Sounds/CallRecord', // Huawei / Honor
    'CallRecordings',
    'PhoneRecord', // Tecno / Infinix / itel (older HiOS / XOS)
    'Recorder/Call', // Tecno / Infinix (newer)
    'Music/Recordings/Call', // some Transsion and MediaTek builds
  ];

  static const _skipTopLevel = {'Android', 'DCIM', 'Pictures', 'Movies', 'WhatsApp', 'Telegram'};
  static final _callFolderName = RegExp(r'call|phonerecord', caseSensitive: false);
  static const audioExtensions = {'m4a', 'mp3', 'amr', 'awb', 'aac', 'wav', 'ogg', 'opus', '3gp'};

  static bool isAudio(String path) {
    final dot = path.lastIndexOf('.');
    return dot != -1 && audioExtensions.contains(path.substring(dot + 1).toLowerCase());
  }

  List<Directory>? _dirs;
  DateTime? _dirsAt;

  static const _learnedKey = 'learned_recording_folders';
  final _prefs = SharedPreferencesAsync();

  // ---------------------------------------------------------------- access

  Future<bool> hasAllFilesAccess() async {
    if (!Platform.isAndroid) return false;
    return Permission.manageExternalStorage.isGranted;
  }

  /// Opens the system "All files access" page. Returns true if granted.
  Future<bool> requestAllFilesAccess() async {
    if (!Platform.isAndroid) return false;
    final granted = (await Permission.manageExternalStorage.request()).isGranted;
    _dirs = null; // more folders may be visible now
    return granted;
  }

  Future<bool> _hasAccess() async {
    if (!Platform.isAndroid) return false;
    return await Permission.manageExternalStorage.isGranted ||
        await Permission.audio.isGranted ||
        await Permission.storage.isGranted;
  }

  /// Asks for READ_MEDIA_AUDIO (Android 13+) or READ_EXTERNAL_STORAGE
  /// (older). Only one of the two applies on a given device.
  Future<bool> ensurePermission() async {
    if (!Platform.isAndroid) return false;
    if (await _hasAccess()) return true;
    final results = await [Permission.audio, Permission.storage].request();
    return results.values.any((s) => s.isGranted || s.isLimited);
  }

  // ------------------------------------------------------------- checking

  /// Tells whether the phone's call recordings can be picked up.
  ///
  /// [thorough] also searches for unknown folder names, which can take a few
  /// seconds on budget phones, so it runs in the background. The quick
  /// version only looks at known and remembered folders and is used when
  /// the agent taps Call.
  Future<RecordingSupport> checkSupport({
    bool requestPermission = true,
    bool thorough = true,
  }) async {
    if (!Platform.isAndroid) return RecordingSupport.unsupported;
    final allowed = requestPermission ? await ensurePermission() : await _hasAccess();
    if (!allowed) return RecordingSupport.noPermission;

    final dirs = thorough ? await _recordingDirs() : await _quickDirs();
    if (await _hasAnyAudio(dirs)) return RecordingSupport.ready;
    if (!await hasAllFilesAccess()) return RecordingSupport.hiddenByPhone;
    return RecordingSupport.notDetected;
  }

  Future<bool> _hasAnyAudio(List<Directory> dirs) async {
    for (final dir in dirs) {
      try {
        await for (final entity in dir.list(recursive: true, followLinks: false)) {
          if (entity is File && isAudio(entity.path)) return true;
        }
      } on FileSystemException {
        continue;
      }
    }
    return false;
  }

  /// Recordings modified within [within], newest first.
  ///
  /// With [deep], falls back to scanning the whole storage when the
  /// recording folders have nothing, so unknown folder names still work.
  Future<List<RecordingFile>> recent({
    Duration within = const Duration(days: 3),
    int limit = 40,
    bool deep = false,
  }) async {
    if (!await _hasAccess()) return const [];

    final since = DateTime.now().subtract(within);
    final found = <String, RecordingFile>{};
    for (final dir in await _recordingDirs()) {
      await _collect(dir, since, found, 0);
    }
    if (found.isEmpty && deep) {
      await _deepScan(Directory(root), since, found, 0);
    }
    final list = found.values.toList()..sort((a, b) => b.modified.compareTo(a.modified));
    return list.take(limit).toList();
  }

  /// Waits for the dialer to finish writing the file and returns the
  /// recording that belongs to this call, if any.
  Future<File?> findFor({
    required DateTime callStart,
    required String phone,
    int attempts = 6,
  }) async {
    if (!await _hasAccess()) return null;

    final threshold = callStart.subtract(const Duration(seconds: 30));
    final tail = phone.length > 6 ? phone.substring(phone.length - 6) : phone;

    for (var attempt = 0; attempt < attempts; attempt++) {
      // The full-storage scan is slower, so it only runs on the 3rd and the
      // last attempt (most phones are found earlier, in a known folder).
      final deepTry = attempt == attempts - 1 || attempt == 2;
      final window = DateTime.now().difference(threshold) + const Duration(seconds: 5);
      final candidates = (await recent(within: window, deep: deepTry))
          .where((r) => !r.modified.isBefore(threshold));

      // Prefer a file whose name has the number in it; many recorders use
      // the contact name instead, so otherwise take the newest one.
      RecordingFile? pick;
      for (final r in candidates) {
        if (r.name.replaceAll(RegExp(r'\D'), '').contains(tail)) {
          pick = r;
          break;
        }
        pick ??= r;
      }
      if (pick != null) {
        await _remember(pick.file.parent);
        return pick.file;
      }

      if (attempt < attempts - 1) {
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
    return null;
  }

  // ------------------------------------------------------------- scanning

  /// Known and remembered folders only. No storage walk, so it's fast.
  Future<List<Directory>> _quickDirs() async {
    final cached = _dirs;
    if (cached != null && cached.isNotEmpty) return cached;

    final paths = <String>{...await _learnedFolders()};
    for (final folder in _knownFolders) {
      final dir = Directory('$root/$folder');
      if (await _exists(dir)) paths.add(dir.path);
    }
    return paths.map(Directory.new).toList();
  }

  Future<List<Directory>> _recordingDirs() async {
    // Walking the storage is slow on budget phones, so the result is kept.
    // An empty result is only kept for a minute, so a folder created by the
    // first recording still shows up soon.
    final cached = _dirs;
    final age = _dirsAt == null ? null : DateTime.now().difference(_dirsAt!);
    if (cached != null && (cached.isNotEmpty || (age != null && age.inSeconds < 60))) {
      return cached;
    }

    final paths = <String>{...await _learnedFolders()};
    for (final folder in _knownFolders) {
      final dir = Directory('$root/$folder');
      if (await _exists(dir)) paths.add(dir.path);
    }
    await _discover(Directory(root), 0, paths);

    final dirs = paths.map(Directory.new).toList();
    _dirs = dirs;
    _dirsAt = DateTime.now();
    return dirs;
  }

  Future<void> _discover(Directory dir, int depth, Set<String> out) async {
    if (depth > 2) return;
    try {
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! Directory) continue;
        final name = entity.path.split('/').last;
        if (name.startsWith('.')) continue;
        if (depth == 0 && _skipTopLevel.contains(name)) continue;

        if (_callFolderName.hasMatch(name)) {
          out.add(entity.path);
        } else {
          await _discover(entity, depth + 1, out);
        }
      }
    } on FileSystemException {
      // Not readable; skip.
    }
  }

  Future<void> _collect(Directory dir, DateTime since, Map<String, RecordingFile> out, int depth) async {
    try {
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is Directory) {
          // Some phones keep recordings in dated sub-folders.
          if (depth < 2) await _collect(entity, since, out, depth + 1);
          continue;
        }
        if (entity is! File || !isAudio(entity.path)) continue;

        final stat = await entity.stat();
        if (stat.size == 0 || stat.modified.isBefore(since)) continue;
        out[entity.path] = RecordingFile(file: entity, modified: stat.modified, size: stat.size);
      }
    } on FileSystemException {
      // Not readable; skip.
    }
  }

  /// Walks the whole shared storage for audio files modified after
  /// [since]. Needs "All files access" on most phones to see everything.
  Future<void> _deepScan(Directory dir, DateTime since, Map<String, RecordingFile> out, int depth) async {
    if (depth > 6) return;
    try {
      await for (final entity in dir.list(followLinks: false)) {
        final name = entity.path.split('/').last;
        if (name.startsWith('.')) continue;

        if (entity is Directory) {
          if (depth == 0 && _skipTopLevel.contains(name)) continue;
          await _deepScan(entity, since, out, depth + 1);
          continue;
        }
        if (entity is! File || !isAudio(entity.path)) continue;

        final stat = await entity.stat();
        if (stat.size == 0 || stat.modified.isBefore(since)) continue;
        out[entity.path] = RecordingFile(file: entity, modified: stat.modified, size: stat.size);
      }
    } on FileSystemException {
      // Not readable; skip.
    }
  }

  Future<List<String>> _learnedFolders() async {
    try {
      final saved = await _prefs.getStringList(_learnedKey) ?? const [];
      final existing = <String>[];
      for (final path in saved) {
        if (await _exists(Directory(path))) existing.add(path);
      }
      return existing;
    } catch (_) {
      return const [];
    }
  }

  Future<void> _remember(Directory folder) async {
    if (folder.path == root) return;
    try {
      final saved = await _prefs.getStringList(_learnedKey) ?? <String>[];
      if (saved.contains(folder.path)) return;
      await _prefs.setStringList(_learnedKey, [...saved, folder.path]);
      _dirs = null;
    } catch (_) {
      // Only an optimisation; the deep scan still works next time.
    }
  }

  Future<bool> _exists(Directory dir) async {
    try {
      return await dir.exists();
    } on FileSystemException {
      return false;
    }
  }
}
