import 'dart:async';
import 'dart:ui' show instantiateImageCodec;

import 'package:core/core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart' show GoRouterHelper;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../blocks/photo_block.dart';
import '../../blocks/scaled_box.dart';
import '../../blocks/table_block.dart';
import '../../blocks/text_block.dart';
import '../../data/providers.dart';
import '../../ink/handwriting.dart';
import '../../ink/ink_controller.dart';
import '../../ink/paper.dart';
import '../../page/ink_clusters.dart';
import '../../widgets/eager_pan.dart';
import '../../page/obstacles.dart';
import '../../export/export_action.dart';
import '../../page/page_layout.dart';
import '../notebooks/notebook_dialog.dart';
import 'pen_tools.dart';

/// Smí v sešitu kreslit prst? `null` = podle zařízení: na telefonu prst
/// kreslí (stránka se posouvá dvěma prsty), na tabletu ne, aby dlaň
/// a prst nekreslily omylem vedle pera.
final fingerDrawsProvider = NotifierProvider<_FingerDraws, bool?>(
  _FingerDraws.new,
);

class _FingerDraws extends Notifier<bool?> {
  @override
  bool? build() => null;
  void set(bool v) => state = v;
}

/// Telefon (bez pera): kratší strana displeje pod 600 bodů.
bool isPhone(BuildContext context) =>
    MediaQuery.sizeOf(context).shortestSide < 600;

/// Zobrazit přepis rukopisu v okraji?
final showTranscriptProvider = NotifierProvider<_ShowTranscript, bool>(
  _ShowTranscript.new,
);

class _ShowTranscript extends Notifier<bool> {
  @override
  bool build() => true;
  void toggle() => state = !state;
}

/// Sešit jako jedna volná stránka: pero, zvýrazňovač a tvary kamkoli,
/// textová pole a tabulky položené do stránky. Rukopis zůstává, přepis
/// se objeví v okraji vedle zápisu.
class NotebookScreen extends ConsumerStatefulWidget {
  const NotebookScreen({
    super.key,
    required this.notebookId,
    this.focusBlockId,
  });
  final String notebookId;

  /// Blok, na který se má stránka po otevření posunout (z přehledu, hledání).
  final String? focusBlockId;

  @override
  ConsumerState<NotebookScreen> createState() => _NotebookScreenState();
}

class _NotebookScreenState extends ConsumerState<NotebookScreen> {
  final _scroll = ScrollController();
  final _ink = InkController();
  final _clusters = InkClusters();
  final Map<InkCluster, Timer> _saveTimers = {};
  final Map<InkCluster, Timer> _recognizeTimers = {};
  bool _inkLoaded = false;
  bool _migrating = false;
  bool _scrolledToTarget = false;
  String? _focusTextId;
  String? _highlightId;
  double _scale = 1;

  /// Přiblížení stránky gestem dvěma prsty (1 = výchozí).
  double _zoom = 1;
  final _hScroll = ScrollController();
  double _padX = 0;

  // Gesto dvěma prsty: zvětšení obrázku, výběru, nebo celé stránky.
  final Map<int, Offset> _touches = {};
  _PinchTarget? _pinch;
  double _pinchStartDist = 0;
  double _pinchLastDist = 0;
  double _pinchStartZoom = 1;
  Offset _pinchPagePoint = Offset.zero;
  String? _pinchImageId;
  double _pinchImageScale = 1;

  @override
  void initState() {
    super.initState();
    final tool = ref.read(inkToolProvider);
    _ink
      ..fingerDraws = false
      ..color = tool.color
      ..width = tool.width
      ..tool = tool.tool
      ..onAdded = _onInkAdded
      ..onRemoved = _onInkRemoved
      ..onModified = _onInkModified;
  }

  void _onInkModified(Set<Object> items) {
    final owners = {for (final it in items) ?_clusters.ownerOf(it)};
    for (final c in owners) {
      _saveTimers[c]?.cancel();
      _saveCluster(c);
    }
    setState(() {});
  }

  @override
  void dispose() {
    for (final t in _saveTimers.values) {
      t.cancel();
    }
    // Rozepsané zápisy se uloží hned.
    for (final c in _saveTimers.keys.toList()) {
      _saveCluster(c);
    }
    for (final t in _recognizeTimers.values) {
      t.cancel();
    }
    _scroll.dispose();
    _hScroll.dispose();
    _ink.dispose();
    super.dispose();
  }

  // --------------------------------------------------------------- data

  /// Načte tahy ze všech zápisů stránky jednou při otevření. Další změny
  /// vznikají tady, takže se kreslicí vrstva při každém uložení neobnovuje.
  void _loadInk(List<Block> blocks) {
    if (_inkLoaded) return;
    _inkLoaded = true;
    for (final b in blocks) {
      if (b.type != BlockType.drawing || !isPlaced(b)) continue;
      final c = InkCluster.fromBlock(b);
      _clusters.addCluster(c);
      _ink.strokes.addAll(c.strokes);
      _ink.shapes.addAll(c.shapes);
    }
    _ink.committed.notify();
    _recognizeMissing();
  }

  /// Zápisy s rukopisem, které ještě nemají přepis (třeba když se minule
  /// nestáhl model), se zkusí převést znovu.
  void _recognizeMissing() {
    if (!HandwritingRecognizer.isSupported) return;
    for (final c in _clusters.clusters) {
      if (c.edited || c.recognized.isNotEmpty || c.writing.isEmpty) continue;
      if (c.frame != null) continue; // kresba v obrázku se nepřepisuje
      _recognizeTimers[c]?.cancel();
      _recognizeTimers[c] = Timer(
        const Duration(milliseconds: 800),
        () => _recognize(c),
      );
    }
  }

  /// Starší bloky (seznam pod sebou) se jednou rozmístí na stránku.
  Future<void> _migrate(List<Block> blocks) async {
    if (_migrating) return;
    _migrating = true;
    var startY = 40.0;
    for (final b in blocks.where(isPlaced)) {
      startY = [startY, _bottomOf(b) + 40].reduce((a, c) => a > c ? a : c);
    }
    final updates = layoutLegacyBlocks(blocks, startY: startY);
    final repo = ref.read(blockRepositoryProvider);
    for (final e in updates.entries) {
      await repo.updateBlockData(e.key, e.value);
    }
    _migrating = false;
  }

  double _bottomOf(Block b) {
    switch (b.type) {
      case BlockType.drawing:
        final c = InkCluster.fromBlock(b);
        return c.bounds?.bottom ?? 0;
      case BlockType.table:
        final rows = (b.data['rows'] as num?)?.toInt() ?? 3;
        return (b.data['y'] as num).toDouble() +
            (rows + 1) * 40 * PageLayout.tableScale +
            60;
      case BlockType.photo:
        return (b.data['y'] as num).toDouble() +
            ((b.data['h'] as num?)?.toDouble() ?? 300);
      default:
        final lines = '\n'.allMatches(b.text).length + 1 + b.text.length ~/ 70;
        return (b.data['y'] as num).toDouble() +
            lines * PageLayout.textSize * 1.5 +
            16;
    }
  }

  double _topOf(Block b) => switch (b.type) {
    BlockType.drawing => InkCluster.fromBlock(b).bounds?.top ?? 0,
    _ => (b.data['y'] as num?)?.toDouble() ?? 0,
  };

  // ------------------------------------------------------------ Zpět

  /// Kroky pro tlačítko Zpět: tahy perem i změny bloků (tabulka, text,
  /// přesun, smazání). Krok vrátí `false`, když už nemá co vrátit.
  final List<Future<bool> Function()> _undo = [];

  Future<void> _undoLast() async {
    while (_undo.isNotEmpty) {
      if (await _undo.removeLast()()) break;
    }
    if (mounted) setState(() {});
  }

  Future<void> _updateBlock(Block b, Map<String, Object?> data) async {
    final before = b.data;
    final repo = ref.read(blockRepositoryProvider);
    Future<bool> Function()? shiftUndo;
    if (b.type == BlockType.table) {
      // Když tabulka vyroste, obsah pod ní se posune dolů.
      final oldH = TableBlockView.sizeOf(b).height * PageLayout.tableScale;
      final newH =
          TableBlockView.sizeOf(b.copyWith(data: data)).height *
          PageLayout.tableScale;
      if (newH > oldH + 1) {
        final y = (b.data['y'] as num).toDouble();
        shiftUndo = await _shiftBelow(y + oldH - 2, newH - oldH, except: b.id);
      }
    }
    final isFrame = b.type == BlockType.photo;
    final fromRect = _frameRect(before), toRect = _frameRect(data);
    _undo.add(() async {
      await repo.updateBlockData(b.id, before);
      if (isFrame) _moveFrameInk(b.id, toRect, fromRect);
      await shiftUndo?.call();
      return true;
    });
    if (isFrame) _moveFrameInk(b.id, fromRect, toRect);
    await repo.updateBlockData(b.id, data);
  }

  Future<void> _deleteBlock(Block b) async {
    final repo = ref.read(blockRepositoryProvider);
    // Kresba v obrázku se smaže s ním a Zpět ji vrátí.
    final ink = [
      for (final c in _clusters.clusters)
        if (c.frame == b.id) (c.strokes.toList(), c.shapes.toList()),
    ];
    for (final (strokes, shapes) in ink) {
      for (final it in [...strokes, ...shapes]) {
        _ink.removeItem(it);
      }
    }
    _undo.add(() async {
      await repo.restoreBlock(b.id);
      for (final (strokes, shapes) in ink) {
        final c = InkCluster(strokes: strokes, shapes: shapes, frame: b.id);
        _clusters.addCluster(c);
        _ink.strokes.addAll(strokes);
        _ink.shapes.addAll(shapes);
        c.creating = repo
            .createBlock(
              notebookId: widget.notebookId,
              type: BlockType.drawing,
              data: c.toData(),
            )
            .then((nb) => c.blockId = nb.id);
      }
      _ink.refresh();
      if (mounted) setState(() {});
      return true;
    });
    await repo.deleteBlock(b.id);
  }

  /// Posune bloky a zápisy rukou, které začínají pod [fromY], o [dy] dolů.
  /// Vrátí krok, který posun vrátí.
  Future<Future<bool> Function()> _shiftBelow(
    double fromY,
    double dy, {
    String? except,
  }) async {
    final repo = ref.read(blockRepositoryProvider);
    final blocks = ref.read(blocksProvider(widget.notebookId)).value ?? [];
    final moved = <String, Map<String, Object?>>{};
    for (final b in blocks) {
      if (b.id == except || b.type == BlockType.drawing || !isPlaced(b)) {
        continue;
      }
      final y = (b.data['y'] as num).toDouble();
      if (y < fromY) continue;
      moved[b.id] = b.data;
      await repo.updateBlockData(b.id, {...b.data, 'y': y + dy});
    }
    // Kresba v obrázku jede s obrázkem, ostatní podle své polohy.
    final clusters = [
      for (final c in _clusters.clusters)
        if (c.frame != null
            ? moved.containsKey(c.frame)
            : (c.bounds?.top ?? -1) >= fromY)
          c,
    ];
    void moveInk(double by) {
      for (final c in clusters) {
        transformInk([...c.strokes, ...c.shapes], dy: by);
        _saveTimers[c]?.cancel();
        _saveCluster(c);
      }
      _ink.refresh();
    }

    moveInk(dy);
    return () async {
      for (final e in moved.entries) {
        await repo.updateBlockData(e.key, e.value);
      }
      moveInk(-dy);
      return true;
    };
  }

  /// Obrázek (rámeček), do kterého padne tah s ohraničením [r].
  String? _frameAt(Rect? r) {
    if (r == null) return null;
    final blocks = ref.read(blocksProvider(widget.notebookId)).value ?? [];
    for (final b in blocks.reversed) {
      if (b.type != BlockType.photo || !isPlaced(b)) continue;
      if (_frameRect(b.data).contains(r.center)) return b.id;
    }
    return null;
  }

  static Rect _frameRect(Map<String, Object?> d) => Rect.fromLTWH(
    (d['x'] as num?)?.toDouble() ?? 0,
    (d['y'] as num?)?.toDouble() ?? 0,
    (d['w'] as num?)?.toDouble() ?? 400,
    (d['h'] as num?)?.toDouble() ?? 300,
  );

  /// Přesune a zvětší kresbu v rámečku [id] podle jeho nové polohy.
  void _moveFrameInk(String id, Rect from, Rect to) {
    if (from == to || from.width <= 0) return;
    final k = to.width / from.width;
    for (final c in _clusters.clusters) {
      if (c.frame != id) continue;
      transformInk(
        [...c.strokes, ...c.shapes],
        cx: from.left,
        cy: from.top,
        scale: k,
        dx: to.left - from.left,
        dy: to.top - from.top,
      );
      _saveTimers[c]?.cancel();
      _saveCluster(c);
    }
    _ink.refresh();
  }

  void _onInkAdded(Object item) {
    _undo.add(() async => _ink.removeItem(item));
    final r = _clusters.add(
      item,
      frame: _frameAt(
        item is InkStroke
            ? inkBounds([item], const [])
            : inkBounds(const [], [item as InkShape]),
      ),
    );
    if (r.isNew) {
      r.cluster.creating = ref
          .read(blockRepositoryProvider)
          .createBlock(
            notebookId: widget.notebookId,
            type: BlockType.drawing,
            data: r.cluster.toData(),
          )
          .then((b) => r.cluster.blockId = b.id);
    }
    _scheduleSave(r.cluster);
    setState(() {}); // výška stránky a okraj s přepisem
  }

  void _onInkRemoved(List<Object> items) {
    for (final c in _clusters.remove(items)) {
      _scheduleSave(c);
    }
    setState(() {});
  }

  void _scheduleSave(InkCluster c) {
    _saveTimers[c]?.cancel();
    _saveTimers[c] = Timer(const Duration(milliseconds: 500), () {
      _saveTimers.remove(c);
      _saveCluster(c);
    });
    if (!c.edited && c.frame == null && HandwritingRecognizer.isSupported) {
      _recognizeTimers[c]?.cancel();
      _recognizeTimers[c] = Timer(
        const Duration(milliseconds: 1500),
        () => _recognize(c),
      );
    }
  }

  Future<void> _saveCluster(InkCluster c) async {
    final id = c.blockId ?? await c.creating;
    if (id == null) return;
    final repo = ref.read(blockRepositoryProvider);
    if (c.isEmpty) {
      await repo.deleteBlock(id);
      _clusters.clusters.remove(c);
    } else {
      await repo.updateBlockData(id, c.toData());
    }
  }

  Future<void> _recognize(InkCluster c) async {
    _recognizeTimers.remove(c);
    final writing = c.writing;
    if (writing.isEmpty) {
      if (c.recognized.isNotEmpty) {
        c.recognized = '';
        _scheduleSave(c);
      }
      return;
    }
    final strokeCount = c.strokes.length;
    final text = await ref.read(handwritingProvider).recognize(writing);
    if (!mounted || text == null || c.edited) return;
    if (c.strokes.length != strokeCount) return; // mezitím přibyly tahy
    if (text != c.recognized) {
      setState(() => c.recognized = text);
      _saveTimers[c]?.cancel();
      _saveCluster(c);
    }
  }

  Future<void> _editTranscript(InkCluster c) async {
    final ctl = TextEditingController(text: c.recognized);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Přepis rukopisu'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          maxLines: null,
          decoration: const InputDecoration(
            helperText: 'Opravený přepis se už automaticky nepřepíše.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Zrušit'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctl.text),
            child: const Text('Uložit'),
          ),
        ],
      ),
    );
    ctl.dispose();
    if (result == null) return;
    setState(() {
      c.recognized = result.trim();
      c.edited = true;
    });
    _saveCluster(c);
  }

  // ------------------------------------------------------------- vkládání

  double _contentBottom(List<Block> blocks) {
    var bottom = 0.0;
    for (final b in blocks.where(isPlaced)) {
      if (b.type == BlockType.drawing) continue;
      final y = _bottomOf(b);
      if (y > bottom) bottom = y;
    }
    for (final c in _clusters.clusters) {
      final y = c.bounds?.bottom ?? 0;
      if (y > bottom) bottom = y;
    }
    return bottom;
  }

  Future<void> _addText(Offset at) async {
    final b = await ref
        .read(blockRepositoryProvider)
        .createBlock(
          notebookId: widget.notebookId,
          type: BlockType.text,
          data: {
            'text': '',
            'x': at.dx,
            'y': at.dy,
            'w': (PageLayout.marginX - 16 - at.dx).clamp(
              200.0,
              PageLayout.defaultTextWidth,
            ),
          },
        );
    setState(() => _focusTextId = b.id);
  }

  Future<void> _addTextBelow(List<Block> blocks) async {
    final y = _contentBottom(blocks) + 24;
    await _addText(Offset(PageLayout.contentLeft, y));
    _scrollToPageY(y);
  }

  /// Prázdný rámeček na kreslení pod obsahem stránky.
  Future<void> _addFrame(List<Block> blocks) async {
    final y = _contentBottom(blocks) + 32;
    final b = await ref
        .read(blockRepositoryProvider)
        .createBlock(
          notebookId: widget.notebookId,
          type: BlockType.photo,
          data: {
            'sketch': true,
            'x': PageLayout.contentLeft,
            'y': y,
            'w': 480.0,
            'h': 320.0,
          },
        );
    _undo.add(() async {
      await ref.read(blockRepositoryProvider).deleteBlock(b.id);
      return true;
    });
    _scrollToPageY(y);
  }

  /// Vrátí tahy na stránku jako nový zápis (Zpět po smazání nebo převodu).
  void _restoreInk(
    List<InkStroke> strokes,
    List<InkShape> shapes, {
    String? frame,
  }) {
    final c = InkCluster(strokes: strokes, shapes: shapes, frame: frame);
    _clusters.addCluster(c);
    _ink.strokes.addAll(strokes);
    _ink.shapes.addAll(shapes);
    c.creating = ref
        .read(blockRepositoryProvider)
        .createBlock(
          notebookId: widget.notebookId,
          type: BlockType.drawing,
          data: c.toData(),
        )
        .then((nb) => c.blockId = nb.id);
    _ink.refresh();
    if (mounted) setState(() {});
  }

  /// Zakroužkovanou kresbu odebere ze stránky; vrátí její tahy a tvary.
  (List<InkStroke>, List<InkShape>) _takeSelection() {
    final strokes = _ink.selected.whereType<InkStroke>().toList();
    final shapes = _ink.selected.whereType<InkShape>().toList();
    _ink.deleteSelection();
    return (strokes, shapes);
  }

  /// Laso → obrázek: kolem kresby vznikne rámeček a kresba k němu patří.
  Future<void> _lassoToImage() async {
    final b = _ink.selectionBounds;
    if (b == null) return;
    final r = b.inflate(16);
    final (strokes, shapes) = _takeSelection();
    final frame = await ref
        .read(blockRepositoryProvider)
        .createBlock(
          notebookId: widget.notebookId,
          type: BlockType.photo,
          data: {
            'sketch': true,
            'x': r.left.clamp(0.0, PageLayout.width - 40),
            'y': r.top.clamp(0.0, double.infinity),
            'w': r.width,
            'h': r.height,
          },
        );
    _restoreInk(strokes, shapes, frame: frame.id);
    _undo.add(() async {
      // Rámeček zmizí, kresba zůstane volně na stránce.
      for (final c in _clusters.clusters) {
        if (c.frame == frame.id) {
          c.frame = null;
          _saveCluster(c);
        }
      }
      await ref.read(blockRepositoryProvider).deleteBlock(frame.id);
      return true;
    });
  }

  /// Laso → text: rukopis se přepíše na textové pole na jeho místě.
  Future<void> _lassoToText() async {
    final b = _ink.selectionBounds;
    if (b == null) return;
    final writing = [
      for (final s in _ink.selected.whereType<InkStroke>())
        if (!s.highlighter) s,
    ];
    final messenger = ScaffoldMessenger.of(context);
    final text = writing.isEmpty
        ? null
        : await ref.read(handwritingProvider).recognize(writing);
    if (!mounted) return;
    if (text == null || text.trim().isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Rukopis se nepodařilo přepsat')),
      );
      return;
    }
    final (strokes, shapes) = _takeSelection();
    final w = b.width.clamp(200.0, PageLayout.marginX - b.left);
    final t = await ref
        .read(blockRepositoryProvider)
        .createBlock(
          notebookId: widget.notebookId,
          type: BlockType.text,
          data: {
            'text': text,
            'x': b.left.clamp(0.0, PageLayout.marginX - 200),
            'y': b.top,
            'w': w,
          },
        );
    _undo.add(() async {
      await ref.read(blockRepositoryProvider).deleteBlock(t.id);
      _restoreInk(strokes, shapes);
      return true;
    });
  }

  void _lassoDelete() {
    final (strokes, shapes) = _takeSelection();
    _undo.add(() async {
      _restoreInk(strokes, shapes);
      return true;
    });
  }

  Future<void> _addTable(List<Block> blocks) async {
    final y = _contentBottom(blocks) + 32;
    await ref
        .read(blockRepositoryProvider)
        .createBlock(
          notebookId: widget.notebookId,
          type: BlockType.table,
          data: {
            ...TableBlockView.emptyData(),
            'x': PageLayout.contentLeft,
            'y': y,
          },
        );
    _scrollToPageY(y);
  }

  void _scrollToPageY(double y, {bool animate = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final target = (y * _scale - 120).clamp(
        0.0,
        _scroll.position.maxScrollExtent,
      );
      if (animate) {
        _scroll.animateTo(
          target,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      } else {
        _scroll.jumpTo(target);
      }
    });
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final nb = ref.watch(notebookProvider(widget.notebookId));
    final blocks = ref.watch(blocksProvider(widget.notebookId));
    final tool = ref.watch(inkToolProvider);
    final fingerDraws =
        ref.watch(fingerDrawsProvider) ??
        (isPhone(context) && !_ink.stylusSeen);
    final showTranscript = ref.watch(showTranscriptProvider);
    _ink
      ..color = tool.color
      ..width = tool.width
      ..tool = tool.tool;
    _ink.fingerDraws = fingerDraws;

    if (nb == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Sešit nenalezen')),
      );
    }
    _ink.gridStep = nb.paper == Paper.grid ? PageLayout.gridStep : null;

    return Scaffold(
      backgroundColor: nb.background == null
          ? Colors.white
          : Color(nb.background!),
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.go('/')),
        title: Row(
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: Color(nb.color),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(nb.title, overflow: TextOverflow.ellipsis)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Exportovat do PDF nebo Wordu',
            icon: const Icon(Icons.ios_share),
            onPressed: blocks.value == null
                ? null
                : () => showExportSheet(context, ref, nb, blocks.value!),
          ),
          IconButton(
            tooltip: showTranscript ? 'Skrýt přepis' : 'Ukázat přepis',
            isSelected: showTranscript,
            icon: const Icon(Icons.subtitles_off_outlined),
            selectedIcon: const Icon(Icons.subtitles_outlined),
            onPressed: ref.read(showTranscriptProvider.notifier).toggle,
          ),
          IconButton(
            tooltip: fingerDraws ? 'Prst kreslí' : 'Prst roluje',
            isSelected: fingerDraws,
            icon: const Icon(Icons.pan_tool_outlined),
            selectedIcon: const Icon(Icons.gesture),
            onPressed: () =>
                ref.read(fingerDrawsProvider.notifier).set(!fingerDraws),
          ),
          IconButton(
            tooltip: 'Vlastnosti sešitu',
            icon: const Icon(Icons.tune),
            onPressed: () async {
              final s = await showNotebookDialog(context, initial: nb);
              if (s == null) return;
              await ref
                  .read(notebookRepositoryProvider)
                  .updateNotebook(
                    nb.copyWith(
                      title: s.title,
                      color: s.color,
                      paper: s.paper,
                      background: () => s.background,
                    ),
                  );
            },
          ),
        ],
      ),
      body: blocks.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Chyba: $e')),
        data: (list) {
          if (list.any((b) => !isPlaced(b))) {
            _migrate(list);
            return const Center(child: CircularProgressIndicator());
          }
          _loadInk(list);
          _maybeScrollToTarget(list);
          return Column(
            children: [
              _HandwritingStatus(
                recognizer: ref.read(handwritingProvider),
                onRetry: _recognizeMissing,
              ),
              Expanded(child: _page(context, nb, list, tool, showTranscript)),
            ],
          );
        },
      ),
      bottomNavigationBar: blocks.value == null
          ? null
          : _toolbar(context, blocks.value!),
    );
  }

  void _maybeScrollToTarget(List<Block> list) {
    final target = widget.focusBlockId;
    if (target == null || _scrolledToTarget) return;
    final b = list.where((x) => x.id == target).firstOrNull;
    if (b == null) return;
    _scrolledToTarget = true;
    _highlightId = target;
    _scrollToPageY(_topOf(b), animate: false);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _highlightId = null);
    });
  }

  Widget _page(
    BuildContext context,
    Notebook nb,
    List<Block> blocks,
    InkTool tool,
    bool showTranscript,
  ) {
    final repo = ref.read(blockRepositoryProvider);
    final textMode = tool.tool == DrawTool.text;
    return LayoutBuilder(
      builder: (context, box) {
        // Výchozí měřítko: stránka na šířku okna, na počítači nejvýš 1:1,
        // na telefonu nejméně 0,55, aby bylo písmo čitelné (stránka se
        // pak posouvá i do strany). Gestem dvěma prsty jde přiblížit.
        final base = (box.maxWidth / PageLayout.width).clamp(0.55, 1.0);
        _scale = base * _zoom;
        final pageScreenW = PageLayout.width * _scale;
        _padX = pageScreenW < box.maxWidth
            ? (box.maxWidth - pageScreenW) / 2
            : 0;
        final pageH = [
          _contentBottom(blocks) + PageLayout.freeSpaceBelow,
          box.maxHeight / _scale,
        ].reduce((a, b) => a > b ? a : b);

        // Tlačítka a záhlaví tabulek berou klepnutí i perem.
        final controls = <Rect>[
          for (final b in blocks)
            if (b.type == BlockType.table && isPlaced(b))
              ...tableControlRects(b),
        ];
        final tables = [
          for (final b in blocks)
            if (b.type == BlockType.table && isPlaced(b)) b,
        ];
        // Úchyt upravované buňky se mění bez překreslení stránky, proto se
        // zjišťuje až při dotyku.
        _ink.blockedAt = (p) =>
            controls.any((r) => r.contains(p)) ||
            (TableBlockView.activeCell.value != null &&
                tables.any(
                  (b) => tableControlRects(b).any((r) => r.contains(p)),
                ));
        final obstacles = obstacleRects(
          blocks,
          scaleOf: (b) => b.id == _pinchImageId ? _pinchImageScale : 1,
        );
        final items = <Widget>[];
        for (final b in blocks) {
          if (b.type == BlockType.drawing) continue;
          final x = (b.data['x'] as num).toDouble();
          final y = (b.data['y'] as num).toDouble();
          final textW =
              (b.data['w'] as num?)?.toDouble() ?? PageLayout.defaultTextWidth;
          final Widget child = switch (b.type) {
            BlockType.text => SizedBox(
              width: textW,
              child: TextBlockView(
                block: b,
                fontSize: PageLayout.textSize,
                width: textW,
                obstacles: obstaclesFor(obstacles, x, y, textW),
                autofocus: b.id == _focusTextId,
                onChanged: (d) => _updateBlock(b, d),
                onEmptyBlur: () => repo.deleteBlock(b.id),
              ),
            ),
            BlockType.table => ScaledBox(
              scale: PageLayout.tableScale,
              child: TableBlockView(
                block: b,
                paperColor: nb.background == null
                    ? Colors.white
                    : Color(nb.background!),
                onChanged: (d) => _updateBlock(b, d),
              ),
            ),
            BlockType.photo => PhotoBlockView(
              block: b,
              scale: b.id == _pinchImageId ? _pinchImageScale : 1,
            ),
            _ => Text('Blok typu ${b.type.name}'),
          };
          final barBelow = y < _barHeight;
          items.add(
            Positioned(
              key: ValueKey(b.id),
              left: x,
              top: textMode && !barBelow ? y - _barHeight : y,
              child: _PlacedItem(
                highlighted: b.id == _highlightId,
                movable: textMode,
                barBelow: barBelow,
                onMoved: (d) => _updateBlock(b, {
                  ...b.data,
                  'x': (x + d.dx).clamp(0.0, PageLayout.width - 100),
                  'y': (y + d.dy).clamp(0.0, double.infinity),
                }),
                onDelete: () => _deleteBlock(b),
                child: child,
              ),
            ),
          );
        }

        final transcripts = <Widget>[
          if (showTranscript)
            for (final c in _clusters.clusters)
              if (c.recognized.isNotEmpty && c.bounds != null)
                Positioned(
                  left: PageLayout.marginX + 10,
                  top: c.bounds!.top,
                  width: PageLayout.width - PageLayout.marginX - 18,
                  child: GestureDetector(
                    onTap: () => _editTranscript(c),
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: c.blockId == _highlightId
                            ? const Color(0x331E88E5)
                            : null,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        c.recognized,
                        style: const TextStyle(
                          fontSize: PageLayout.transcriptSize,
                          height: 1.3,
                          color: Color(0xFF2E7D32),
                        ),
                      ),
                    ),
                  ),
                ),
        ];

        final page = SizedBox(
          width: PageLayout.width,
          height: pageH,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Klepnutí do prázdna s nástrojem Text založí textové pole.
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: textMode
                      ? (d) => _addText(
                          Offset(
                            d.localPosition.dx.clamp(
                              0,
                              PageLayout.marginX - 200,
                            ),
                            d.localPosition.dy - 14,
                          ),
                        )
                      : null,
                  child: CustomPaint(painter: _PagePaperPainter(nb.paper)),
                ),
              ),
              ...transcripts,
              ...items,
              // Kreslicí vrstva nad vším: pero píše i přes text (podtržení,
              // zvýraznění). S nástrojem Text se vypne, aby šlo psát do polí.
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: textMode,
                  child: _PageInkLayer(controller: _ink),
                ),
              ),
              // Nabídka k zakroužkované kresbě (laso).
              ListenableBuilder(
                listenable: _ink.live,
                builder: (context, _) {
                  final b = _ink.selectionBounds;
                  if (b == null || _ink.lassoDraft != null) {
                    return const SizedBox.shrink();
                  }
                  return Positioned(
                    left: b.left.clamp(0.0, PageLayout.width - 520),
                    top: b.bottom + 18,
                    child: _LassoMenu(
                      onImage: _lassoToImage,
                      onText: _lassoToText,
                      onDelete: _lassoDelete,
                    ),
                  );
                },
              ),
            ],
          ),
        );

        final scrollPhysics = _pinch != null
            ? const NeverScrollableScrollPhysics()
            : null;
        return Listener(
          onPointerDown: (e) => _touchDown(e, blocks),
          onPointerMove: (e) => _touchMove(e, blocks),
          onPointerUp: (e) => _touchUp(e, blocks),
          onPointerCancel: (e) => _touchUp(e, blocks),
          child: ScrollConfiguration(
            // Pero stránku neroluje, píše. Roluje prst, kolečko a touchpad.
            behavior: ScrollConfiguration.of(context).copyWith(
              dragDevices: {
                PointerDeviceKind.touch,
                PointerDeviceKind.trackpad,
              },
            ),
            child: SingleChildScrollView(
              controller: _scroll,
              physics: scrollPhysics,
              child: SingleChildScrollView(
                controller: _hScroll,
                physics: scrollPhysics,
                scrollDirection: Axis.horizontal,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: _padX),
                  child: SizedBox(
                    width: pageScreenW,
                    height: pageH * _scale,
                    child: Transform.scale(
                      scale: _scale,
                      alignment: Alignment.topLeft,
                      child: OverflowBox(
                        alignment: Alignment.topLeft,
                        minWidth: PageLayout.width,
                        maxWidth: PageLayout.width,
                        minHeight: pageH,
                        maxHeight: pageH,
                        child: page,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // ------------------------------------------------------ gesta dvěma prsty

  /// Bod stránky pod bodem [local] v okně.
  Offset _toPage(Offset local) => Offset(
    ((_hScroll.hasClients ? _hScroll.offset : 0) + local.dx - _padX) / _scale,
    ((_scroll.hasClients ? _scroll.offset : 0) + local.dy) / _scale,
  );

  (Offset, double) _midAndDist() {
    final ps = _touches.values.take(2).toList();
    return ((ps[0] + ps[1]) / 2, (ps[0] - ps[1]).distance);
  }

  void _touchDown(PointerDownEvent e, List<Block> blocks) {
    if (e.kind != PointerDeviceKind.touch) return;
    _touches[e.pointer] = e.localPosition;
    if (_touches.length != 2) return;
    // Druhý prst: první nekreslí, ale se druhým posouvá a zvětšuje stránku.
    _ink.cancelTouch();
    final (mid, dist) = _midAndDist();
    final pp = _toPage(mid);
    _pinchStartDist = _pinchLastDist = dist;
    _pinchPagePoint = pp;
    _pinchStartZoom = _zoom;
    final image = blocks.where((b) {
      if (b.type != BlockType.photo) return false;
      final r = Rect.fromLTWH(
        (b.data['x'] as num).toDouble(),
        (b.data['y'] as num).toDouble(),
        (b.data['w'] as num?)?.toDouble() ?? 400,
        (b.data['h'] as num?)?.toDouble() ?? 300,
      );
      return r.inflate(20).contains(pp);
    }).lastOrNull;
    final sel = _ink.selectionBounds;
    setState(() {
      if (image != null) {
        _pinch = _PinchTarget.image;
        _pinchImageId = image.id;
        _pinchImageScale = 1;
      } else if (sel != null && sel.inflate(40).contains(pp)) {
        _pinch = _PinchTarget.selection;
      } else {
        _pinch = _PinchTarget.page;
      }
    });
  }

  void _touchMove(PointerMoveEvent e, List<Block> blocks) {
    if (!_touches.containsKey(e.pointer)) return;
    _touches[e.pointer] = e.localPosition;
    if (_pinch == null || _touches.length < 2) return;
    final (mid, dist) = _midAndDist();
    if (_pinchStartDist < 10) return;
    switch (_pinch!) {
      case _PinchTarget.image:
        setState(
          () => _pinchImageScale = (dist / _pinchStartDist).clamp(0.1, 10.0),
        );
      case _PinchTarget.selection:
        final b = _ink.selectionBounds;
        if (b != null && _pinchLastDist > 10) {
          _ink.scaleSelection(dist / _pinchLastDist, b.center);
        }
        _pinchLastDist = dist;
      case _PinchTarget.page:
        final z = (_pinchStartZoom * dist / _pinchStartDist).clamp(0.5, 4.0);
        // Malá změna vzdálenosti prstů: jen posun stránky dvěma prsty.
        if ((z - _zoom).abs() >= 0.01) setState(() => _zoom = z);
        // Bod stránky pod prsty zůstane na místě.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) {
            _scroll.jumpTo(
              (_pinchPagePoint.dy * _scale - mid.dy).clamp(
                0.0,
                _scroll.position.maxScrollExtent,
              ),
            );
          }
          if (_hScroll.hasClients) {
            _hScroll.jumpTo(
              (_pinchPagePoint.dx * _scale + _padX - mid.dx).clamp(
                0.0,
                _hScroll.position.maxScrollExtent,
              ),
            );
          }
        });
    }
  }

  void _touchUp(PointerEvent e, List<Block> blocks) {
    _touches.remove(e.pointer);
    if (_pinch == null || _touches.length >= 2) return;
    final target = _pinch!;
    if (target == _PinchTarget.image) {
      final b = blocks.where((x) => x.id == _pinchImageId).firstOrNull;
      if (b != null && (_pinchImageScale - 1).abs() > 0.01) {
        final w = ((b.data['w'] as num?)?.toDouble() ?? 400) * _pinchImageScale;
        final h = ((b.data['h'] as num?)?.toDouble() ?? 300) * _pinchImageScale;
        _updateBlock(b, {
          ...b.data,
          'w': w.clamp(40.0, PageLayout.width),
          'h': h.clamp(30.0, 4000.0),
        });
      }
    } else if (target == _PinchTarget.selection) {
      _ink.commitSelection();
    }
    setState(() {
      _pinch = null;
      _pinchImageId = null;
      _pinchImageScale = 1;
    });
  }

  // -------------------------------------------------------------- obrázky

  Future<void> _addImage(List<Block> blocks, ImageSource source) async {
    final picker = ImagePicker();
    final XFile? file;
    try {
      file = await picker.pickImage(
        source: source,
        maxWidth: 2000,
        maxHeight: 2000,
        imageQuality: 85,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Obrázek nejde načíst: $e')));
      }
      return;
    }
    if (file == null) return;
    final bytes = await file.readAsBytes();
    final codec = await instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final iw = frame.image.width.toDouble(), ih = frame.image.height.toDouble();
    frame.image.dispose();
    final media = await ref.read(mediaStoreProvider).save(bytes);
    // Výchozí šířka: polovina stránky, výšku dá poměr stran.
    const w = 480.0;
    final h = ih <= 0 ? 360.0 : w * ih / iw;
    final y = _contentBottom(blocks) + 24;
    await ref
        .read(blockRepositoryProvider)
        .createBlock(
          notebookId: widget.notebookId,
          type: BlockType.photo,
          data: {
            'media': media,
            'x': PageLayout.contentLeft,
            'y': y,
            'w': w,
            'h': h,
          },
        );
    _scrollToPageY(y);
  }

  Future<void> _chooseImage(List<Block> blocks) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Vyfotit'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Vybrat z galerie nebo souborů'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source != null) await _addImage(blocks, source);
  }

  Widget _toolbar(BuildContext context, List<Block> blocks) {
    final tool = ref.watch(inkToolProvider);
    final n = ref.read(inkToolProvider.notifier);
    Widget toolBtn(DrawTool t, IconData icon, String tip) => IconButton(
      tooltip: tip,
      isSelected: tool.tool == t,
      style: IconButton.styleFrom(
        backgroundColor: tool.tool == t
            ? Theme.of(context).colorScheme.secondaryContainer
            : null,
      ),
      icon: Icon(icon, color: tool.tool == t ? Color(tool.color) : null),
      onPressed: () => n.setTool(t),
    );
    final shapeSelected = const {
      DrawTool.line,
      DrawTool.arrow,
      DrawTool.rect,
      DrawTool.circle,
    }.contains(tool.tool);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    toolBtn(DrawTool.pen, Icons.edit_outlined, 'Pero'),
                    toolBtn(
                      DrawTool.highlighter,
                      Icons.border_color_outlined,
                      'Zvýrazňovač',
                    ),
                    PopupMenuButton<DrawTool>(
                      tooltip: 'Tvary',
                      onSelected: n.setTool,
                      itemBuilder: (_) => [
                        for (final (t, icon, name) in drawTools)
                          if (const {
                            DrawTool.line,
                            DrawTool.arrow,
                            DrawTool.rect,
                            DrawTool.circle,
                          }.contains(t))
                            PopupMenuItem(
                              value: t,
                              child: ListTile(
                                leading: Icon(icon),
                                title: Text(name),
                              ),
                            ),
                      ],
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: shapeSelected
                              ? Theme.of(context).colorScheme.secondaryContainer
                              : null,
                        ),
                        child: Icon(
                          shapeSelected
                              ? drawTools
                                    .firstWhere((d) => d.$1 == tool.tool)
                                    .$2
                              : Icons.category_outlined,
                          color: shapeSelected ? Color(tool.color) : null,
                        ),
                      ),
                    ),
                    toolBtn(
                      DrawTool.select,
                      Icons.highlight_alt,
                      'Laso: zakroužkujte kresbu, pak ji posuňte, zvětšete, '
                      'udělejte z ní obrázek nebo ji přepište na text',
                    ),
                    toolBtn(
                      DrawTool.eraser,
                      Icons.cleaning_services_outlined,
                      'Guma',
                    ),
                    toolBtn(
                      DrawTool.text,
                      Icons.title,
                      'Text: klepněte kamkoli do stránky',
                    ),
                    const PenToolButton(),
                    IconButton(
                      tooltip: 'Zpět',
                      icon: const Icon(Icons.undo),
                      onPressed: _undoLast,
                    ),
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: () => _addTextBelow(blocks),
                      icon: const Icon(Icons.keyboard_outlined),
                      label: const Text('Psát'),
                    ),
                    TextButton.icon(
                      onPressed: () => _addFrame(blocks),
                      icon: const Icon(Icons.crop_free),
                      label: const Text('Rámeček'),
                    ),
                    TextButton.icon(
                      onPressed: () => _chooseImage(blocks),
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: const Text('Obrázek'),
                    ),
                    TextButton.icon(
                      onPressed: () => _addTable(blocks),
                      icon: const Icon(Icons.table_chart_outlined),
                      label: const Text('Tabulka'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Položka ve stránce (text, tabulka). S nástrojem Text má úchyt pro
/// přesun a nabídku.
/// Výška lišty s úchytem a košem nad položkou (v jednotkách stránky).
const double _barHeight = 48;

/// Položka na stránce. S nástrojem T má nad sebou (nebo pod sebou, když je
/// u horního okraje) lištu s velkým úchytem pro přesun a košem. Lišta je
/// uvnitř rozměrů položky, jinak by na ni nešlo klepnout.
class _PlacedItem extends StatelessWidget {
  const _PlacedItem({
    required this.child,
    required this.highlighted,
    required this.movable,
    required this.barBelow,
    required this.onMoved,
    required this.onDelete,
  });

  final Widget child;
  final bool highlighted;
  final bool movable;
  final bool barBelow;
  final void Function(Offset delta) onMoved;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final body = AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      decoration: BoxDecoration(
        color: highlighted ? const Color(0x331E88E5) : null,
        border: movable
            ? Border.all(color: const Color(0x661E88E5), width: 1.5)
            : null,
        borderRadius: BorderRadius.circular(4),
      ),
      child: child,
    );
    if (!movable) return body;
    final bar = _MoveHandle(onMoved: onMoved, onDelete: onDelete);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: barBelow ? [body, bar] : [bar, body],
    );
  }
}

class _MoveHandle extends StatefulWidget {
  const _MoveHandle({required this.onMoved, required this.onDelete});
  final void Function(Offset delta) onMoved;
  final VoidCallback onDelete;

  @override
  State<_MoveHandle> createState() => _MoveHandleState();
}

class _MoveHandleState extends State<_MoveHandle> {
  Offset _drag = Offset.zero;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Transform.translate(
      offset: _drag,
      child: SizedBox(
        height: _barHeight,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            EagerPan(
              onUpdate: (d) => setState(() => _drag += d.delta),
              onEnd: (_) {
                widget.onMoved(_drag);
                setState(() => _drag = Offset.zero);
              },
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Row(
                  children: [
                    Icon(Icons.open_with, size: 26, color: scheme.primary),
                    const SizedBox(width: 6),
                    Text('Přesunout', style: TextStyle(color: scheme.primary)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onDelete,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.delete_outline,
                  size: 26,
                  color: scheme.onErrorContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PagePaperPainter extends CustomPainter {
  const _PagePaperPainter(this.paper);
  final Paper paper;

  @override
  void paint(Canvas canvas, Size size) {
    PaperPainter(paper: paper).paint(canvas, size);
    // Okraj stránky pro přepis rukopisu.
    canvas.drawLine(
      const Offset(PageLayout.marginX, 0),
      Offset(PageLayout.marginX, size.height),
      Paint()
        ..color = const Color(0x40E57373)
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_PagePaperPainter old) => old.paper != paper;
}

/// Kreslicí vrstva stránky. Je průhledná pro dotyky, které nekreslí
/// (prst, když prst roluje), takže pod ní jde rolovat a psát do polí.
class _PageInkLayer extends StatelessWidget {
  const _PageInkLayer({required this.controller});
  final InkController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: {
        _InkClaim: GestureRecognizerFactoryWithHandlers<_InkClaim>(
          () => _InkClaim(c),
          (r) => r.controller = c,
        ),
      },
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: c.pointerDown,
        onPointerMove: c.pointerMove,
        onPointerUp: c.pointerUp,
        onPointerCancel: c.pointerCancel,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(child: CustomPaint(painter: _Committed(c))),
            CustomPaint(painter: _Live(c)),
          ],
        ),
      ),
    );
  }
}

class _InkClaim extends EagerGestureRecognizer {
  _InkClaim(this.controller);
  InkController controller;

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      controller.accepts(event) && super.isPointerAllowed(event);
}

class _Committed extends CustomPainter {
  _Committed(this.c) : super(repaint: c.committed);
  final InkController c;

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawPicture(c.committedPicture());

  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_Committed old) => old.c != c;
}

class _Live extends CustomPainter {
  _Live(this.c) : super(repaint: c.live);
  final InkController c;

  @override
  void paint(Canvas canvas, Size size) {
    final s = c.current;
    if (s != null) paintStroke(canvas, s, c.predicted);
    final shape = c.currentShape;
    if (shape != null) paintShape(canvas, shape);
    final sel = Paint()
      ..color = const Color(0xFF1E88E5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final lasso = c.lassoDraft;
    if (lasso != null && lasso.length > 1) {
      canvas.drawPath(
        Path()..addPolygon(lasso, false),
        Paint()
          ..color = const Color(0x991E88E5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
    final b = c.selectionBounds;
    if (b != null) {
      final r = b.inflate(8);
      canvas.drawRect(r, sel..color = const Color(0xFF1E88E5));
      // Roh pro změnu velikosti perem nebo myší.
      canvas.drawCircle(
        r.bottomRight,
        10,
        Paint()..color = const Color(0xFF1E88E5),
      );
    }
  }

  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_Live old) => old.c != c;
}

enum _PinchTarget { image, selection, page }

/// Pruh nad stránkou, když se stahuje model rukopisu nebo převod nejde.
class _HandwritingStatus extends StatelessWidget {
  const _HandwritingStatus({required this.recognizer, required this.onRetry});

  final HandwritingRecognizer recognizer;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        recognizer.downloading,
        recognizer.problem,
      ]),
      builder: (context, _) {
        final problem = recognizer.problem.value;
        if (recognizer.downloading.value) {
          return const _StatusBar(
            text: 'Stahuji model češtiny pro přepis rukopisu…',
          );
        }
        if (problem == null) return const SizedBox.shrink();
        return _StatusBar(
          text: 'Přepis rukopisu nefunguje. $problem',
          action: TextButton(
            onPressed: onRetry,
            child: const Text('Zkusit znovu'),
          ),
        );
      },
    );
  }
}

class _StatusBar extends StatelessWidget {
  const _StatusBar({required this.text, this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          children: [
            Expanded(child: Text(text)),
            ?action,
          ],
        ),
      ),
    );
  }
}

/// Nabídka k zakroužkované kresbě.
class _LassoMenu extends StatelessWidget {
  const _LassoMenu({
    required this.onImage,
    required this.onText,
    required this.onDelete,
  });

  final VoidCallback onImage;
  final VoidCallback onText;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 3,
      borderRadius: BorderRadius.circular(24),
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton.icon(
              onPressed: onImage,
              icon: const Icon(Icons.crop_free),
              label: const Text('Udělat obrázek'),
            ),
            TextButton.icon(
              onPressed: onText,
              icon: const Icon(Icons.text_fields),
              label: const Text('Přepsat na text'),
            ),
            TextButton.icon(
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Smazat'),
            ),
          ],
        ),
      ),
    );
  }
}
