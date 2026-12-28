// The flow writes photos to the app's cache: the camera's full-size shots
// and the cropped uploads. They are images of an identity document and a
// face, so none should outlive its use: the flow deletes each file as soon
// as it is done with it (the React Native SDK needs the app's `removeFile`
// for this; Dart deletes files itself).

/// Deletes a file; never throws.
typedef Discard = Future<void> Function(String path);

/// Files the flow made and still needs (the photos to upload), deleted
/// together when they are done with.
class Scratch {
  /// Files deleted with [discard].
  Scratch(this._discard);

  final Discard _discard;
  final Set<String> _paths = {};

  /// Keeps [path] until it is dropped or cleared.
  void keep(String path) => _paths.add(path);

  /// Deletes [path] now.
  void drop(String? path) {
    if (path == null) return;
    _paths.remove(path);
    _forget(path);
  }

  /// Deletes every file kept.
  void clear() {
    for (final p in _paths) {
      _forget(p);
    }
    _paths.clear();
  }

  /// How many files are kept.
  int get size => _paths.length;

  void _forget(String path) {
    try {
      _discard(path).catchError((Object _) {});
    } catch (_) {
      // A missing file, a read-only path: nothing to do.
    }
  }
}
