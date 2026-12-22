/// Sends a stream of values where only the newest one matters.
///
/// The online host produces 20 snapshots a second, more than Firestore can
/// commit to one document on a slow connection. Queuing them all would make the
/// guest watch an ever older fight, so at most [maxInFlight] sends run at once
/// and, while they do, each new value replaces the one still waiting.
class LatestOnlySender<T extends Object> {
  LatestOnlySender(this._send, {this.maxInFlight = 3});

  final Future<void> Function(T value) _send;
  final int maxInFlight;

  int _inFlight = 0;
  T? _waiting;

  void add(T value) {
    if (_inFlight >= maxInFlight) {
      _waiting = value;
      return;
    }
    _run(value);
  }

  Future<void> _run(T value) async {
    _inFlight++;
    try {
      await _send(value);
    } catch (_) {
      // A lost value is superseded by the next one.
    }
    _inFlight--;
    final next = _waiting;
    if (next != null) {
      _waiting = null;
      add(next);
    }
  }
}
