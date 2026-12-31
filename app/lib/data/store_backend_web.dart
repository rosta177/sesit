import 'package:shared_preferences/shared_preferences.dart';

import 'store_backend.dart';

class PlatformStoreBackend implements StoreBackend {
  final _prefs = SharedPreferencesAsync();

  @override
  Future<StoredData?> read() async {
    final n = await _prefs.getString(notebooksKey);
    if (n == null) return null;
    return StoredData(n, await _prefs.getString(blocksKey));
  }

  @override
  Future<void> write(StoredData data) async {
    await _prefs.setString(notebooksKey, data.notebooks);
    await _prefs.setString(blocksKey, data.blocks ?? '[]');
  }

  @override
  Future<void> appendErrorLog(String text) async {}

  @override
  Future<String> describe() async => 'web';

  @override
  Future<String?> takeErrorLog() async => null;
}
