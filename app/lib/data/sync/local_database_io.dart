import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast_io.dart';

import 'local_store.dart';

Future<String> _path(String name) async {
  final dir = Directory('${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}sync');
  await dir.create(recursive: true);
  return '${dir.path}${Platform.pathSeparator}$name.db';
}

/// The local copy named [name], in the app's data folder.
Future<LocalStore> openLocalStore(String name) async => LocalStore.open(databaseFactoryIo, await _path(name));

/// Erases the local copy named [name]: its file is deleted (D74).
Future<void> deleteLocalStore(String name) async => databaseFactoryIo.deleteDatabase(await _path(name));
