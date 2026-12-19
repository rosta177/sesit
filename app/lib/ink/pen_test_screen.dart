import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'ink_canvas.dart';
import 'ink_controller.dart';

/// Měřicí obrazovka pro první krok podle architektury (kap. 21):
/// ověří odezvu pera na tabletu a tlak pera v prohlížeči.
class PenTestScreen extends StatefulWidget {
  const PenTestScreen({super.key});

  @override
  State<PenTestScreen> createState() => _PenTestScreenState();
}

class _PenTestScreenState extends State<PenTestScreen> {
  final _ink = InkController();
  final _stats = _PenStats();
  final _shown = ValueNotifier<_Snapshot>(const _Snapshot());
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ink.width = 3;
    SchedulerBinding.instance.addTimingsCallback(_stats.onTimings);
    SchedulerBinding.instance.addPersistentFrameCallback(_stats.onFrame);
    _ticker = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => _shown.value = _stats.snapshot(),
    );
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _stats.active = false; // persistentní callback nejde odebrat
    SchedulerBinding.instance.removeTimingsCallback(_stats.onTimings);
    _ink.dispose();
    _shown.dispose();
    super.dispose();
  }

  void _stress() {
    final rnd = math.Random(1);
    final size = context.size ?? const Size(800, 800);
    _ink.addAll([
      for (var i = 0; i < 300; i++) _randomStroke(rnd, size.width, size.height),
    ]);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Přidáno 300 tahů (celkem ${_ink.strokes.length}). '
          'Kreslete dál a sledujte, jestli se odezva nezhoršila.',
        ),
      ),
    );
  }

  InkStroke _randomStroke(math.Random rnd, double w, double h) {
    var x = rnd.nextDouble() * w, y = rnd.nextDouble() * h;
    var a = rnd.nextDouble() * math.pi * 2;
    final s = InkStroke(color: 0xFF90A4AE, width: 2, input: InkInput.stylus);
    for (var i = 0; i < 60; i++) {
      a += (rnd.nextDouble() - 0.5) * 0.6;
      x += math.cos(a) * 4;
      y += math.sin(a) * 4;
      s.points.add(InkPoint(x, y, 0.3 + rnd.nextDouble() * 0.5, i * 4.0));
    }
    return s;
  }

  Future<void> _copyReport() async {
    final text = _stats.report(context, _ink);
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Výsledek je ve schránce. Vložte ho do chatu.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Test pera'),
        actions: [
          IconButton(
            tooltip: 'Zpět o tah',
            icon: const Icon(Icons.undo),
            onPressed: _ink.undo,
          ),
          IconButton(
            tooltip: 'Vymazat',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: () {
              _ink.clear();
              _stats.reset();
            },
          ),
          IconButton(
            tooltip: 'Zkopírovat výsledek',
            icon: const Icon(Icons.copy_all_outlined),
            onPressed: _copyReport,
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              setState(() {
                switch (v) {
                  case 'predict':
                    _ink.prediction = !_ink.prediction;
                  case 'finger':
                    _ink.fingerDraws = !_ink.fingerDraws;
                  case 'stress':
                    _stress();
                }
              });
            },
            itemBuilder: (_) => [
              CheckedPopupMenuItem(
                value: 'predict',
                checked: _ink.prediction,
                child: const Text('Predikce hrotu'),
              ),
              CheckedPopupMenuItem(
                value: 'finger',
                checked: _ink.fingerDraws,
                child: const Text('Kreslit prstem'),
              ),
              const PopupMenuItem(
                value: 'stress',
                child: Text('Zátěž: přidat 300 tahů'),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          ValueListenableBuilder(
            valueListenable: _shown,
            builder: (context, s, _) => _StatsBar(s, ink: _ink),
          ),
          const Divider(height: 1),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: InkCanvas(
                    controller: _ink,
                    onPointerEvent: _stats.onPointer,
                  ),
                ),
                const Positioned(
                  left: 16,
                  right: 16,
                  bottom: 16,
                  child: IgnorePointer(
                    child: Text(
                      'Kreslete perem rychlé kruhy a čáry a sledujte mezeru mezi '
                      'hrotem a koncem čáry. Zkuste to s predikcí i bez ní '
                      '(nabídka vpravo nahoře). Gumou na peru se maže. '
                      'Nakonec klepněte na Zkopírovat výsledek.',
                      style: TextStyle(color: Color(0x99000000), fontSize: 13),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatsBar extends StatelessWidget {
  const _StatsBar(this.s, {required this.ink});
  final _Snapshot s;
  final InkController ink;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    String ms(double? v) => v == null ? '–' : '${v.toStringAsFixed(1)} ms';
    final items = <String>[
      'Vstup: ${s.kind}',
      'Tlak: ${s.pressure == null ? '–' : s.pressure!.toStringAsFixed(2)}'
          '${s.pressureRange == null ? '' : ' (rozsah ${s.pressureRange})'}',
      if (s.tilt != null) 'Náklon: ${s.tilt}°',
      'Body: ${s.eventsPerSec.toStringAsFixed(0)}/s',
      'Snímky: ${s.framesPerSec.toStringAsFixed(0)}/s',
      'Stáří bodu: ${ms(s.inputAgeMs)}',
      'Vykreslení: ${ms(s.rasterMs)}',
      'Odhad zpoždění: ${ms(s.totalLatencyMs)}',
      'Predikce: ${ink.prediction ? 'zap' : 'vyp'}',
      'Prst: ${ink.fingerDraws ? 'kreslí' : 'roluje'}',
    ];
    return Container(
      width: double.infinity,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Wrap(
        spacing: 16,
        runSpacing: 4,
        children: [for (final t in items) Text(t, style: style)],
      ),
    );
  }
}

@immutable
class _Snapshot {
  const _Snapshot({
    this.kind = '–',
    this.pressure,
    this.pressureRange,
    this.tilt,
    this.eventsPerSec = 0,
    this.framesPerSec = 0,
    this.inputAgeMs,
    this.rasterMs,
    this.totalLatencyMs,
  });

  final String kind;
  final double? pressure;
  final String? pressureRange;
  final int? tilt;
  final double eventsPerSec;
  final double framesPerSec;
  final double? inputAgeMs;
  final double? rasterMs;
  final double? totalLatencyMs;
}

/// Sbírá měření. Nemění stav widgetů, aby měření samo nezdržovalo kreslení.
class _PenStats {
  bool active = true;

  String kind = '–';
  double? pressure;
  double? pMin, pMax;
  double? tilt;
  bool pressureVaries = false;

  final _moveTimes = Queue<int>(); // µs, okno 1 s
  final _frameTimes = Queue<int>(); // µs, okno 1 s, jen snímky při kreslení
  Duration? _lastMoveStamp;
  bool _drawing = false;

  final _ages = <double>[]; // ms, stáří posledního bodu na začátku snímku
  final _rasters = <double>[]; // ms
  final _allEventRates = <double>[];

  int get _nowUs => DateTime.now().microsecondsSinceEpoch;

  void reset() {
    pMin = pMax = null;
    pressureVaries = false;
    _ages.clear();
    _rasters.clear();
    _allEventRates.clear();
  }

  void onPointer(PointerEvent e) {
    kind = switch (e.kind) {
      PointerDeviceKind.stylus => 'pero',
      PointerDeviceKind.invertedStylus => 'guma pera',
      PointerDeviceKind.touch => 'prst',
      PointerDeviceKind.mouse => 'myš',
      PointerDeviceKind.trackpad => 'touchpad',
      _ => '?',
    };
    if (e is PointerDownEvent) _drawing = true;
    if (e is PointerUpEvent || e is PointerCancelEvent) {
      _drawing = false;
      _lastMoveStamp = null;
    }
    if (e is PointerMoveEvent || e is PointerDownEvent) {
      if (e.kind == PointerDeviceKind.stylus) {
        final p = InkController.pressureOf(e);
        pressure = p;
        pMin = pMin == null ? p : math.min(pMin!, p);
        pMax = pMax == null ? p : math.max(pMax!, p);
        if (pMax! - pMin! > 0.05) pressureVaries = true;
        tilt = e.tilt;
      } else {
        pressure = null;
        tilt = null;
      }
    }
    if (e is PointerMoveEvent) {
      _moveTimes.add(_nowUs);
      _lastMoveStamp = e.timeStamp;
    }
  }

  /// Na začátku každého snímku: jak starý je poslední bod, který snímek
  /// vykreslí. Časy událostí i snímků jsou ze stejných systémových hodin
  /// (Android: uptime, web: performance.now), takže rozdíl dává smysl.
  void onFrame(Duration frameStamp) {
    if (!active || !_drawing) return;
    _frameTimes.add(_nowUs);
    final last = _lastMoveStamp;
    if (last == null) return;
    final vsync = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    final ageMs = (vsync - last).inMicroseconds / 1000;
    if (ageMs >= 0 && ageMs < 500) _push(_ages, ageMs);
  }

  void onTimings(List<FrameTiming> timings) {
    if (!active || !_drawing) return;
    for (final t in timings) {
      _push(_rasters, t.rasterDuration.inMicroseconds / 1000);
    }
  }

  static void _push(List<double> l, double v) {
    l.add(v);
    if (l.length > 600) l.removeAt(0);
  }

  static double? _median(List<double> l) {
    if (l.isEmpty) return null;
    final s = [...l]..sort();
    return s[s.length ~/ 2];
  }

  _Snapshot snapshot() {
    final now = _nowUs;
    while (_moveTimes.isNotEmpty && now - _moveTimes.first > 1000000) {
      _moveTimes.removeFirst();
    }
    while (_frameTimes.isNotEmpty && now - _frameTimes.first > 1000000) {
      _frameTimes.removeFirst();
    }
    final eps = _moveTimes.length.toDouble();
    if (_drawing && eps > 10) _push(_allEventRates, eps);
    final age = _median(_ages);
    final raster = _median(_rasters);
    final fps = _frameTimes.length.toDouble();
    // Bod čeká na začátek snímku, pak se snímek sestaví a vykreslí
    // a zobrazí se nejdřív s dalším obnovením displeje.
    final frameMs = fps > 30 ? 1000 / fps : 16.7;
    final total = age == null || raster == null ? null : age + raster + frameMs;
    return _Snapshot(
      kind: kind,
      pressure: pressure,
      pressureRange: pMin == null
          ? null
          : '${pMin!.toStringAsFixed(2)}–${pMax!.toStringAsFixed(2)}',
      tilt: tilt == null ? null : (tilt! * 180 / math.pi).round(),
      eventsPerSec: eps,
      framesPerSec: fps,
      inputAgeMs: age,
      rasterMs: raster,
      totalLatencyMs: total,
    );
  }

  String report(BuildContext context, InkController ink) {
    final s = snapshot();
    final mq = MediaQuery.of(context);
    final rates = [..._allEventRates]..sort();
    final rate = rates.isEmpty ? null : rates[rates.length ~/ 2];
    String ms(double? v) =>
        v == null ? 'nezměřeno' : '${v.toStringAsFixed(1)} ms';
    return [
      'Test pera, Zápisník prototyp',
      'Platforma: ${kIsWeb ? 'web' : defaultTargetPlatform.name}, '
          'obrazovka ${mq.size.width.round()}×${mq.size.height.round()} '
          '@${mq.devicePixelRatio.toStringAsFixed(2)}',
      'Pero zaznamenáno: ${ink.stylusSeen ? 'ano' : 'ne'}',
      'Tlak pera: ${pMin == null
          ? 'nezměřen'
          : pressureVaries
          ? 'funguje (${s.pressureRange})'
          : 'nemění se (${s.pressureRange})'}',
      'Náklon: ${tilt == null ? 'nezměřen' : '${s.tilt}°'}',
      'Body pera za sekundu (medián): ${rate?.toStringAsFixed(0) ?? 'nezměřeno'}',
      'Stáří bodu na začátku snímku (medián): ${ms(_median(_ages))}',
      'Vykreslení snímku (medián): ${ms(_median(_rasters))}',
      'Odhad zpoždění pero → obraz: ${ms(s.totalLatencyMs)}',
      'Predikce: ${ink.prediction ? 'zapnutá' : 'vypnutá'}',
      'Počet tahů na ploše: ${ink.strokes.length}',
    ].join('\n');
  }
}
