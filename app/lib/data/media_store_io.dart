import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'media_store.dart';

class PlatformMediaStore implements MediaStore {
  Future<Directory> _dir() async {
    final base = await getApplicationDocumentsDirectory();
    final d = Directory('${base.path}/obrazky');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  @override
  Future<String> save(Uint8List bytes, {String ext = 'jpg'}) async {
    final name = '${const Uuid().v4()}.$ext';
    final f = File('${(await _dir()).path}/$name');
    await f.writeAsBytes(bytes, flush: true);
    return 'local:$name';
  }

  @override
  Future<Uint8List?> load(String ref) async {
    if (!ref.startsWith('local:')) return null;
    final f = File('${(await _dir()).path}/${ref.substring(6)}');
    return await f.exists() ? f.readAsBytes() : null;
  }
}
