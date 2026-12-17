import 'dart:io';

import 'package:drift/native.dart';
import 'package:led_banner_studio/data/database/app_database.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

/// Opens the persistent WAL-enabled [AppDatabase] in the app documents folder.
Future<AppDatabase> openAppDatabase() async {
  final documentsDir = await getApplicationDocumentsDirectory();
  final dbFile = File(path.join(documentsDir.path, 'led_banner_studio.sqlite'));
  final executor = NativeDatabase.createInBackground(dbFile);
  return AppDatabase(executor, enableWal: true);
}

/// Opens an in-memory [AppDatabase] fallback if persistent storage fails.
AppDatabase openInMemoryFallbackDatabase() {
  return AppDatabase(NativeDatabase.memory());
}
