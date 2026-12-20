import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'media_store.dart';

/// Ve webovém prototypu se obrázky ukládají do úložiště prohlížeče.
/// Místa je tam málo (jednotky MB), pro zkoušení to stačí.
class PlatformMediaStore implements MediaStore {
  final _prefs = SharedPreferencesAsync();

  @override
  Future<String> save(Uint8List bytes, {String ext = 'jpg'}) async {
    final id = const Uuid().v4();
    await _prefs.setString('zapisnik.img.$id', base64Encode(bytes));
    return 'web:$id';
  }

  @override
  Future<Uint8List?> load(String ref) async {
    if (!ref.startsWith('web:')) return null;
    final s = await _prefs.getString('zapisnik.img.${ref.substring(4)}');
    return s == null ? null : base64Decode(s);
  }
}
