import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:core/core.dart';

import '../data/media_store.dart';
import '../ink/ink_controller.dart';
import '../page/ink_clusters.dart';
import '../page/page_layout.dart';

/// Všechno, co export sešitu potřebuje: bloky s polohou, zápisy rukou
/// a načtené fotky.
class ExportData {
  ExportData({
    required this.notebook,
    required this.blocks,
    required this.clusters,
    required this.photos,
  });

  final Notebook notebook;

  /// Text, tabulky a fotky s polohou na stránce.
  final List<Block> blocks;
  final List<InkCluster> clusters;

  /// Data fotek podle id bloku.
  final Map<String, Uint8List> photos;

  /// Výška obsahu stránky v jednotkách stránky.
  double get contentBottom {
    var bottom = 0.0;
    for (final c in clusters) {
      final b = c.bounds;
      if (b != null && b.bottom > bottom) bottom = b.bottom;
    }
    for (final b in blocks) {
      final y = (b.data['y'] as num).toDouble();
      final h = switch (b.type) {
        BlockType.photo => (b.data['h'] as num?)?.toDouble() ?? 300,
        BlockType.table =>
          (((b.data['rows'] as num?)?.toInt() ?? 3) * 40 + 40) *
              PageLayout.tableScale,
        _ => (b.text.length / 60 + 2) * PageLayout.textSize * 1.5,
      };
      if (y + h > bottom) bottom = y + h;
    }
    return bottom + 40;
  }

  static Future<ExportData> load(
    Notebook nb,
    List<Block> all,
    MediaStore media,
  ) async {
    final blocks = <Block>[];
    final clusters = <InkCluster>[];
    final photos = <String, Uint8List>{};
    for (final b in all) {
      if (b.deleted || !isPlaced(b)) continue;
      if (b.type == BlockType.drawing) {
        final c = InkCluster.fromBlock(b);
        if (!c.isEmpty) clusters.add(c);
        continue;
      }
      if (b.type == BlockType.text && b.text.trim().isEmpty) continue;
      if (b.type == BlockType.photo) {
        final ref = b.data['media'] as String?;
        final bytes = ref == null ? null : await media.load(ref);
        if (bytes == null) continue;
        photos[b.id] = bytes;
      }
      blocks.add(b);
    }
    return ExportData(
      notebook: nb,
      blocks: blocks,
      clusters: clusters,
      photos: photos,
    );
  }
}

/// Vykreslí zápis rukou do PNG (průhledné pozadí), [pixelRatio] pixelů
/// na jednotku stránky. Vrátí `null` pro prázdný zápis.
Future<Uint8List?> renderClusterPng(
  InkCluster c, {
  double pixelRatio = 2,
}) async {
  final bounds = c.bounds;
  if (bounds == null) return null;
  final r = bounds.inflate(6);
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)
    ..scale(pixelRatio)
    ..translate(-r.left, -r.top);
  for (final s in c.strokes) {
    paintStroke(canvas, s, const []);
  }
  for (final s in c.shapes) {
    paintShape(canvas, s);
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(
    (r.width * pixelRatio).ceil().clamp(1, 8000),
    (r.height * pixelRatio).ceil().clamp(1, 8000),
  );
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data?.buffer.asUint8List();
}

/// Je to PNG (jinak bereme JPEG)?
bool isPng(Uint8List b) =>
    b.length > 4 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E;
