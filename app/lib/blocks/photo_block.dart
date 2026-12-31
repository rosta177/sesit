import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/providers.dart';

/// Obrázek nebo náčrtek (`sketch: true`, bez souboru) položený ve stránce.
/// Kresba perem uvnitř rámečku k němu patří a hýbe se s ním.
///
/// Obrázek položený ve stránce. Rozměry `w` a `h` jsou v jednotkách
/// stránky; perem se do něj kreslí kreslicí vrstvou stránky nad ním,
/// originál zůstává netknutý.
class PhotoBlockView extends ConsumerWidget {
  const PhotoBlockView({super.key, required this.block, this.scale = 1});

  final Block block;

  /// Dočasné zvětšení během gesta dvěma prsty.
  final double scale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final w = ((block.data['w'] as num?)?.toDouble() ?? 400) * scale;
    final h = ((block.data['h'] as num?)?.toDouble() ?? 300) * scale;
    final media = block.data['media'] as String?;
    final bytes = media == null ? null : ref.watch(mediaBytesProvider(media));
    return SizedBox(
      width: w,
      height: h,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: Colors.black12),
          borderRadius: BorderRadius.circular(2),
        ),
        child: switch (bytes) {
          // Náčrtek: prázdný rámeček, do kterého se kreslí perem.
          null when block.data['sketch'] == true => const SizedBox.expand(),
          null => const Center(child: Text('Obrázek chybí')),
          AsyncData(value: final b?) => Image.memory(
            b,
            fit: BoxFit.fill,
            gaplessPlayback: true,
          ),
          AsyncData() => const Center(
            child: Text('Obrázek není v tomto zařízení'),
          ),
          AsyncError() => const Center(child: Text('Obrázek nejde načíst')),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }
}
