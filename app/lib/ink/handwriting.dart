import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_digital_ink_recognition/google_mlkit_digital_ink_recognition.dart'
    as mlkit;

/// Převod ručně psaného textu na text přes Google ML Kit (architektura kap. 11).
///
/// Běží jen na Androidu a iOS, přímo v zařízení. Model češtiny (~20 MB)
/// se stáhne při prvním použití, pak funguje offline. Ve webové verzi
/// převod není, kresba počká na otevření v Androidu.
class HandwritingRecognizer {
  HandwritingRecognizer({this.language = 'cs'});

  final String language;
  final _models = mlkit.DigitalInkRecognizerModelManager();
  mlkit.DigitalInkRecognizer? _recognizer;
  Future<bool>? _ready;

  /// Stav stahování modelu pro zobrazení v UI.
  final downloading = ValueNotifier<bool>(false);

  /// Poslední chyba převodu (null = v pořádku), ukáže se v okraji stránky.
  final problem = ValueNotifier<String?>(null);

  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<bool> _ensureModel() => _ready ??= () async {
    try {
      if (!await _models.isModelDownloaded(language)) {
        downloading.value = true;
        debugPrint('Rukopis: stahuji model $language');
        final ok = await _models.downloadModel(language, isWifiRequired: false);
        downloading.value = false;
        if (!ok) {
          _ready = null; // zkusí se znovu příště
          problem.value = 'Model češtiny se nepodařilo stáhnout.';
          debugPrint('Rukopis: model se nestáhl');
          return false;
        }
      }
      _recognizer = mlkit.DigitalInkRecognizer(languageCode: language);
      problem.value = null;
      debugPrint('Rukopis: model připraven');
      return true;
    } catch (e) {
      downloading.value = false;
      _ready = null;
      problem.value = 'Model rukopisu nejde připravit: $e';
      debugPrint('Rukopis: model se nepodařilo připravit: $e');
      return false;
    }
  }();

  /// Převede tahy na text, řádek po řádku. Vrátí `null`, když převod
  /// není k dispozici (web, model se nestáhl).
  Future<String?> recognize(List<InkStroke> strokes) async {
    if (!isSupported || strokes.isEmpty) return null;
    if (!await _ensureModel()) return null;
    final r = _recognizer!;
    final out = <String>[];
    String pre = '';
    for (final line in groupStrokesIntoLines(strokes)) {
      final ink = mlkit.Ink();
      // Čas bodů je uložený od začátku každého tahu, ML Kit chce čas
      // rostoucí přes celý řádek: tahy se seřadí za sebe s mezerou.
      var offset = 0.0;
      for (final s in line) {
        final st = mlkit.Stroke();
        for (final p in s.points) {
          st.points.add(
            mlkit.StrokePoint(x: p.x, y: p.y, t: (offset + p.t).round()),
          );
        }
        offset += (s.points.isEmpty ? 0 : s.points.last.t) + 150;
        ink.strokes.add(st);
      }
      try {
        final candidates = await r.recognize(
          ink,
          context: mlkit.DigitalInkRecognitionContext(
            preContext: pre.isEmpty ? null : pre,
          ),
        );
        if (candidates.isNotEmpty) {
          final text = candidates.first.text.trim();
          if (text.isNotEmpty) {
            out.add(text);
            pre = text.length > 20 ? text.substring(text.length - 20) : text;
          }
        }
      } catch (e) {
        problem.value = 'Převod rukopisu selhal: $e';
        debugPrint('Rukopis: převod selhal: $e');
        return null;
      }
    }
    problem.value = null;
    debugPrint('Rukopis: rozpoznáno ${out.join(' ').length} znaků');
    return out.join('\n');
  }

  Future<void> dispose() async {
    downloading.dispose();
    problem.dispose();
    await _recognizer?.close();
  }
}
