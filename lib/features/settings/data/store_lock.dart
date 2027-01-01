/// Runs one read-and-write of the stored preferences at a time.
library;

export 'store_lock_stub.dart'
    if (dart.library.js_interop) 'store_lock_web.dart';
