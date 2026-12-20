import 'dart:typed_data';

import 'media_store_io.dart'
    if (dart.library.js_interop) 'media_store_web.dart'
    as impl;

/// Úložiště obrázků v zařízení pro prototyp.
///
/// Na Androidu a iOS jsou soubory ve složce aplikace, ve webové verzi
/// v úložišti prohlížeče. Až bude Firebase, originály půjdou na Disk
/// uživatele a náhledy do Firebase Storage (architektura kap. 9); bloky
/// drží jen odkaz `media`, takže se změní jen tahle třída.
abstract interface class MediaStore {
  Future<String> save(Uint8List bytes, {String ext = 'jpg'});
  Future<Uint8List?> load(String ref);

  factory MediaStore() = impl.PlatformMediaStore;
}
