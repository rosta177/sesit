import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'datastore_reader.dart';
import 'store_backend.dart';

/// Sešity a bloky jako dva soubory JSON ve složce aplikace.
///
/// Sestavení do 15 ukládala všechno jako dva dlouhé řetězce do
/// `shared_preferences`. Při prvním spuštění se odtud data jednou
/// přečtou (na Androidu přímo ze souboru DataStore, bez volání pluginu)
/// a dál se píše už jen do souborů. Staré záznamy zůstávají jako záloha.
class PlatformStoreBackend implements StoreBackend {
  Directory? _dir;

  Future<Directory> _dataDir() async {
    if (_dir != null) return _dir!;
    final base = await getApplicationSupportDirectory();
    final d = Directory('${base.path}/zapisnik');
    if (!await d.exists()) await d.create(recursive: true);
    return _dir = d;
  }

  File _file(Directory d, String name) => File('${d.path}/$name');

  @override
  Future<StoredData?> read() async {
    final d = await _dataDir();
    final n = _file(d, 'sesity.json');
    if (await n.exists()) {
      final b = _file(d, 'bloky.json');
      debugPrint('Data: načtena ze souborů');
      return StoredData(
        await n.readAsString(),
        await b.exists() ? await b.readAsString() : null,
      );
    }
    final old = await _readLegacy();
    if (old != null) {
      // Před převodem si odložíme kopii, kdyby se něco pokazilo.
      await _file(d, 'zaloha-sesity.json').writeAsString(old.notebooks);
      await _file(d, 'zaloha-bloky.json').writeAsString(old.blocks ?? '');
      await write(old);
      debugPrint('Data: převzata ze starého úložiště do souborů');
    } else {
      debugPrint('Data: zatím žádná');
    }
    return old;
  }

  Future<StoredData?> _readLegacy() async {
    if (Platform.isAndroid) {
      final base = await getApplicationSupportDirectory();
      final f = File(
        '${base.path}/datastore/FlutterSharedPreferences.preferences_pb',
      );
      if (await f.exists()) {
        final map = readDataStoreStrings(await f.readAsBytes());
        final n = map[notebooksKey];
        if (n != null) return StoredData(n, map[blocksKey]);
      }
    }
    final prefs = SharedPreferencesAsync();
    final n = await prefs.getString(notebooksKey);
    if (n == null) return null;
    return StoredData(n, await prefs.getString(blocksKey));
  }

  Future<void> _writing = Future.value();

  @override
  Future<void> write(StoredData data) {
    // Zápisy jdou po sobě, aby se dva nepřekrývaly.
    return _writing = _writing.catchError((_) {}).then((_) async {
      final d = await _dataDir();
      await _atomicWrite(_file(d, 'bloky.json'), data.blocks ?? '[]');
      await _atomicWrite(_file(d, 'sesity.json'), data.notebooks);
    });
  }

  @override
  Future<void> appendErrorLog(String text) async {
    final f = _file(await _dataDir(), 'chyby.log');
    if (await f.exists() && await f.length() > 200000) return;
    await f.writeAsString(
      '${DateTime.now().toIso8601String()}\n$text\n\n',
      mode: FileMode.append,
      flush: true,
    );
  }

  @override
  Future<String> describe() async {
    final base = await getApplicationSupportDirectory();
    final files = [
      '${base.path}/zapisnik/sesity.json',
      '${base.path}/zapisnik/bloky.json',
      '${base.path}/zapisnik/zaloha-bloky.json',
      '${base.path}/datastore/FlutterSharedPreferences.preferences_pb',
    ];
    final out = StringBuffer('Uložená data:');
    for (final path in files) {
      final f = File(path);
      final size = await f.exists() ? await f.length() : null;
      out.write(
        '\n  ${path.split('/').last}: '
        '${size == null ? 'není' : '${(size / 1024).round()} kB'}',
      );
    }
    return out.toString();
  }

  @override
  Future<String?> takeErrorLog() async {
    final f = _file(await _dataDir(), 'chyby.log');
    if (!await f.exists()) return null;
    final text = await f.readAsString();
    await f.rename('${f.path}.precteno');
    return text.trim().isEmpty ? null : text;
  }

  Future<void> _atomicWrite(File f, String content) async {
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsBytes(utf8.encode(content), flush: true);
    await tmp.rename(f.path);
  }
}
