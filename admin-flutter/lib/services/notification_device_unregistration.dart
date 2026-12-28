class NotificationDeviceUnregistration {
  String? _fid;
  Future<void>? _inFlight;

  String? get fid => _fid;

  void updateFid(String fid) {
    if (fid.isNotEmpty) _fid = fid;
  }

  Future<void> unregister({
    required Future<void> Function(String fid) send,
    required void Function(Object error) onError,
  }) {
    final pending = _inFlight;
    if (pending != null) return pending;

    final fid = _fid;
    if (fid == null || fid.isEmpty) return Future<void>.value();

    _fid = null;
    late final Future<void> operation;
    operation = _send(fid, send, onError).whenComplete(() {
      if (identical(_inFlight, operation)) _inFlight = null;
    });
    _inFlight = operation;
    return operation;
  }

  Future<void> _send(
    String fid,
    Future<void> Function(String fid) send,
    void Function(Object error) onError,
  ) async {
    try {
      await send(fid);
    } catch (error) {
      onError(error);
    } finally {
      if (_fid == fid) _fid = null;
    }
  }
}
