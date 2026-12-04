/// Serializes native source mutations. A newer request invalidates older work,
/// but never lets two setAudioSource calls mutate the player concurrently.
class PlaybackCommands {
  int _version = 0;
  Future<void> _tail = Future<void>.value();
  bool _closed = false;

  int invalidate() => ++_version;
  bool isCurrent(int version) => !_closed && version == _version;

  Future<void> run(Future<void> Function(bool Function() current) action) {
    final version = invalidate();
    final next = _tail.then((_) async {
      if (isCurrent(version)) {
        await action(() => isCurrent(version));
      }
    });
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }

  void close() {
    _closed = true;
    invalidate();
  }
}
