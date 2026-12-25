import 'package:sembast_web/sembast_web.dart';

import 'local_store.dart';

/// The local copy named [name], in the browser's IndexedDB.
Future<LocalStore> openLocalStore(String name) => LocalStore.open(databaseFactoryWeb, 'alembra-$name');
