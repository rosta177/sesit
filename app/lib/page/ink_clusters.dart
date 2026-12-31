import 'dart:async';
import 'dart:ui';

import 'package:core/core.dart';

import 'page_layout.dart';

/// Shluk tahů = jeden „zápis“ rukou. Ukládá se jako jeden blok kresby,
/// má svůj čas vzniku (pro chronologický přehled) a svůj přepis.
class InkCluster {
  InkCluster({
    this.blockId,
    List<InkStroke>? strokes,
    List<InkShape>? shapes,
    DateTime? lastTouched,
    this.recognized = '',
    this.edited = false,
    this.frame,
  }) : strokes = strokes ?? [],
       shapes = shapes ?? [],
       lastTouched = lastTouched ?? DateTime.now();

  /// `null`, dokud se blok v úložišti nevytvoří.
  String? blockId;
  Future<String>? creating;
  final List<InkStroke> strokes;
  final List<InkShape> shapes;
  DateTime lastTouched;
  String recognized;
  bool edited;

  /// Id obrázku nebo náčrtku, do kterého zápis patří. Takový zápis se
  /// hýbe a zvětšuje s rámečkem a nepřepisuje se na text.
  String? frame;

  Rect? get bounds => inkBounds(strokes, shapes);
  bool get isEmpty => strokes.isEmpty && shapes.isEmpty;

  /// Tahy, které jsou nejspíš text (bez zvýrazňovače).
  List<InkStroke> get writing => [
    for (final s in strokes)
      if (!s.highlighter) s,
  ];

  Map<String, Object?> toData() => {
    'page': true,
    'strokes': [for (final s in strokes) s.toJson()],
    'shapes': [for (final s in shapes) s.toJson()],
    'recognizedText': recognized,
    'recognizedEdited': edited,
    'frame': ?frame,
  };

  factory InkCluster.fromBlock(Block b) => InkCluster(
    blockId: b.id,
    strokes: [
      for (final s in (b.data['strokes'] as List?) ?? const [])
        InkStroke.fromJson(Map<String, Object?>.from(s as Map)),
    ],
    shapes: [
      for (final s in (b.data['shapes'] as List?) ?? const [])
        InkShape.fromJson(Map<String, Object?>.from(s as Map)),
    ],
    lastTouched: b.updatedAt,
    recognized: (b.data['recognizedText'] as String?) ?? '',
    edited: (b.data['recognizedEdited'] as bool?) ?? false,
    frame: b.data['frame'] as String?,
  );
}

/// Rozdělení tahů na stránce do zápisů.
///
/// Nový tah patří k naposledy psanému zápisu, když od něj uplynuly nejvýš
/// [joinWindow] a tah leží blízko jeho ohraničení. Jinak začne nový zápis.
/// Díky tomu má každý zápis svůj čas a přepis vedle sebe.
class InkClusters {
  InkClusters({this.joinWindow = const Duration(minutes: 3)});

  final Duration joinWindow;
  final List<InkCluster> clusters = [];
  final Map<Object, InkCluster> _owner = {};

  void addCluster(InkCluster c) {
    clusters.add(c);
    for (final s in c.strokes) {
      _owner[s] = c;
    }
    for (final s in c.shapes) {
      _owner[s] = c;
    }
  }

  InkCluster? ownerOf(Object item) => _owner[item];

  /// Přiřadí nový tah nebo tvar do zápisu a vrátí ho. [isNew] říká,
  /// jestli zápis právě vznikl.
  ///
  /// [frame] je rámeček (obrázek), do kterého tah padl; spojí se jen se
  /// zápisem ve stejném rámečku.
  ({InkCluster cluster, bool isNew}) add(
    Object item, {
    DateTime? now,
    String? frame,
  }) {
    final t = now ?? DateTime.now();
    final itemBounds = item is InkStroke
        ? inkBounds([item], const [])
        : inkBounds(const [], [item as InkShape]);
    InkCluster? best;
    for (final c in clusters) {
      if (c.isEmpty) continue;
      if (c.frame != frame) continue;
      if (t.difference(c.lastTouched) > joinWindow) continue;
      final b = c.bounds;
      if (b == null || itemBounds == null) continue;
      // Blízko = na dalším řádku pod zápisem nebo hned vedle něj (mezera
      // mezi slovy). Kresba o kus dál je samostatný zápis, aby se její
      // tahy nepletly do přepisu textu.
      final zone = frame != null
          ? b.inflate(400)
          : Rect.fromLTRB(
              b.left - 100,
              b.top - 60,
              b.right + 100,
              b.bottom + 90,
            );
      if (!zone.overlaps(itemBounds)) continue;
      if (best == null || c.lastTouched.isAfter(best.lastTouched)) best = c;
    }
    final isNew = best == null;
    final cluster = best ?? InkCluster(lastTouched: t, frame: frame);
    if (isNew) clusters.add(cluster);
    if (item is InkStroke) {
      cluster.strokes.add(item);
    } else {
      cluster.shapes.add(item as InkShape);
    }
    cluster.lastTouched = t;
    _owner[item] = cluster;
    return (cluster: cluster, isNew: isNew);
  }

  /// Odebere tahy a tvary, vrátí dotčené zápisy.
  Set<InkCluster> remove(Iterable<Object> items) {
    final touched = <InkCluster>{};
    for (final it in items) {
      final c = _owner.remove(it);
      if (c == null) continue;
      c.strokes.remove(it);
      c.shapes.remove(it);
      touched.add(c);
    }
    return touched;
  }
}
