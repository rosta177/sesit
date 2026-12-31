import 'store_backend_io.dart'
    if (dart.library.js_interop) 'store_backend_web.dart'
    as impl;

/// Kam se ukládají sešity a bloky v zařízení.
///
/// Na Androidu a iOS do souborů ve složce aplikace, ve webové verzi
/// do úložiště prohlížeče.
abstract interface class StoreBackend {
  /// Vrátí uložený JSON sešitů a bloků, nebo `null`, když ještě nic není.
  Future<StoredData?> read();

  Future<void> write(StoredData data);

  /// Připíše záznam do deníku chyb (jen v zařízení).
  Future<void> appendErrorLog(String text);

  /// Krátký popis uložených dat (velikosti souborů) pro hlášení chyb.
  Future<String> describe();

  /// Vrátí deník chyb od posledního přečtení a vyprázdní ho.
  Future<String?> takeErrorLog();

  factory StoreBackend() = impl.PlatformStoreBackend;
}

class StoredData {
  const StoredData(this.notebooks, this.blocks);

  final String notebooks;
  final String? blocks;
}

const notebooksKey = 'zapisnik.notebooks.v1';
const blocksKey = 'zapisnik.blocks.v1';
