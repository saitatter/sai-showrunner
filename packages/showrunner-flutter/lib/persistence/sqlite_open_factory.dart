import 'package:sqlite_async/native.dart';
import 'package:sqlite_async/sqlite_async.dart';

final class ShowrunnerSqliteOpenFactory extends NativeSqliteOpenFactory {
  ShowrunnerSqliteOpenFactory(String path)
    : super(
        path: path,
        sqliteOptions: const SqliteOptions(
          journalMode: null,
          maxReaders: 2,
          // The upstream debug default records bound viewer values in DevTools.
          profileQueries: false,
          synchronous: SqliteSynchronous.full,
          lockTimeout: Duration(seconds: 15),
        ),
      );
  @override
  List<String> pragmaStatements(SqliteOpenOptions options) => [
    ...super.pragmaStatements(options),
    'PRAGMA foreign_keys = ON',
  ];
}
