import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast_io.dart';

import 'local_store.dart';

/// The local copy named [name], in the app's data folder.
Future<LocalStore> openLocalStore(String name) async {
  final dir = Directory('${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}sync');
  await dir.create(recursive: true);
  return LocalStore.open(databaseFactoryIo, '${dir.path}${Platform.pathSeparator}$name.db');
}
