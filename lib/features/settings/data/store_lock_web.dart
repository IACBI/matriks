import 'dart:async';
import 'dart:js_interop';

@JS('navigator.locks')
external _LockManager? get _locks;

extension type _LockManager(JSObject _) implements JSObject {
  external JSPromise<JSAny?> request(String name, JSFunction callback);
}

/// How long the lock outlives a write. Browsers show a write to other tabs a
/// moment later, and can grant them the lock before that.
const _propagation = Duration(milliseconds: 100);

/// Runs while this tab still holds the lock after its last write.
Timer? _release;
Completer<void>? _held;

/// Holds a Web Lock shared by every tab of the app while [action] runs, so
/// that no tab writes between another one's read and write. Calls must not
/// overlap within a tab.
///
/// Runs [action] without it where the browser has no locks (an insecure
/// origin) or refuses one.
Future<void> withStoreLock(Future<void> Function() action) async {
  final locks = _locks;
  if (locks == null) return action();
  if (_release case final timer?) {
    // Still ours: a quick second change must not wait, the tab may close.
    timer.cancel();
    _release = null;
  } else {
    await _acquire(locks);
  }
  try {
    await action();
  } finally {
    _release = Timer(_propagation, () {
      _release = null;
      _held?.complete();
      _held = null;
    });
  }
}

Future<void> _acquire(_LockManager locks) async {
  final granted = Completer<void>();
  JSPromise hold(JSAny? _) {
    final held = _held = Completer<void>();
    granted.complete();
    return held.future.toJS;
  }

  locks
      .request('matriks.preferences', hold.toJS)
      .toDart
      .then(
        (_) {},
        onError: (Object _) {
          if (!granted.isCompleted) granted.complete();
        },
      )
      .ignore();
  await granted.future;
}
