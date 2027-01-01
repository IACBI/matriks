/// Only browser tabs share a store; elsewhere the app is its only writer.
Future<void> withStoreLock(Future<void> Function() action) => action();
