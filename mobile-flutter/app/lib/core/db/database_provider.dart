import 'dart:io';

import 'package:app/core/db/app_database.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Opens the persistent on-device SQLite database for Water Smart Bill.
QueryExecutor openPersistentConnection({
  String dbFileName = 'water_smart_bill.sqlite',
}) {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, dbFileName));
    return NativeDatabase.createInBackground(file);
  });
}

/// Application-wide Drift database provider.
///
/// Override in tests with `AppDatabase(NativeDatabase.memory())`.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase(openPersistentConnection());
  ref.onDispose(db.close);
  return db;
});
