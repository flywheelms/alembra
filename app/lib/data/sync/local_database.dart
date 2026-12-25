/// Opens the local copy's database: a file in the app's data folder on
/// desktop, IndexedDB on web (G4).
library;

export 'local_database_io.dart' if (dart.library.js_interop) 'local_database_web.dart';
