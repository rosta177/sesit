import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart' show GoRouterHelper;
import 'package:material_ui/material_ui.dart';

import '../../blocks/table_block.dart';
import '../../blocks/text_block.dart';
import '../../data/providers.dart';
import '../../ink/handwriting.dart';
import '../../ink/ink_controller.dart';
import '../../ink/paper.dart';
import '../../page/ink_clusters.dart';
import '../../page/page_layout.dart';
import '../notebooks/notebook_dialog.dart';
import 'pen_tools.dart';

/// Smí v sešitu kreslit prst? Výchozí ne: prst roluje, kreslí pero a myš.
final fingerDrawsProvider = NotifierProvider<_FingerDraws, bool>(
  _FingerDraws.new,
);

class _FingerDraws extends Notifier<bool> {
  @override
  bool build() => false;
  void toggle() => state = !state;
}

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
      ..onRemoved = _onInkRemoved;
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
        return (b.data['y'] as num).toDouble() + (rows + 1) * 40 + 60;
      default:
        final lines = '\n'.allMatches(b.text).length + 1 + b.text.length ~/ 70;
        return (b.data['y'] as num).toDouble() + lines * 28 + 16;
    }
  }

  double _topOf(Block b) => switch (b.type) {
    BlockType.drawing => InkCluster.fromBlock(b).bounds?.top ?? 0,
    _ => (b.data['y'] as num?)?.toDouble() ?? 0,
  };

  void _onInkAdded(Object item) {
    final r = _clusters.add(item);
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
    if (!c.edited && HandwritingRecognizer.isSupported) {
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
    final fingerDraws = ref.watch(fingerDrawsProvider);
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
            onPressed: ref.read(fingerDrawsProvider.notifier).toggle,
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
          return _page(context, nb, list, tool, showTranscript);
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
        final viewW = box.maxWidth.clamp(0.0, 1100.0);
        _scale = viewW / PageLayout.width;
        final pageH = [
          _contentBottom(blocks) + PageLayout.freeSpaceBelow,
          box.maxHeight / _scale,
        ].reduce((a, b) => a > b ? a : b);

        final items = <Widget>[];
        for (final b in blocks) {
          if (b.type == BlockType.drawing) continue;
          final x = (b.data['x'] as num).toDouble();
          final y = (b.data['y'] as num).toDouble();
          final Widget child = switch (b.type) {
            BlockType.text => SizedBox(
              width:
                  (b.data['w'] as num?)?.toDouble() ??
                  PageLayout.defaultTextWidth,
              child: TextBlockView(
                block: b,
                autofocus: b.id == _focusTextId,
                onChanged: (d) => repo.updateBlockData(b.id, d),
                onEmptyBlur: () => repo.deleteBlock(b.id),
              ),
            ),
            BlockType.table => TableBlockView(
              block: b,
              onChanged: (d) => repo.updateBlockData(b.id, d),
            ),
            _ => Text('Blok typu ${b.type.name}'),
          };
          items.add(
            Positioned(
              key: ValueKey(b.id),
              left: x,
              top: y,
              child: _PlacedItem(
                highlighted: b.id == _highlightId,
                movable: textMode,
                onMoved: (d) => repo.updateBlockData(b.id, {
                  ...b.data,
                  'x': (x + d.dx).clamp(0.0, PageLayout.width - 100),
                  'y': (y + d.dy).clamp(0.0, double.infinity),
                }),
                onDelete: () => repo.deleteBlock(b.id),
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
                          fontSize: 15,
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
            ],
          ),
        );

        return ScrollConfiguration(
          // Pero stránku neroluje, píše. Roluje prst, kolečko a touchpad.
          behavior: ScrollConfiguration.of(context).copyWith(
            dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.trackpad},
          ),
          child: SingleChildScrollView(
            controller: _scroll,
            child: Center(
              child: SizedBox(
                width: viewW,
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
        );
      },
    );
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
                      onPressed: _ink.undo,
                    ),
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: () => _addTextBelow(blocks),
                      icon: const Icon(Icons.keyboard_outlined),
                      label: const Text('Psát'),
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
class _PlacedItem extends StatelessWidget {
  const _PlacedItem({
    required this.child,
    required this.highlighted,
    required this.movable,
    required this.onMoved,
    required this.onDelete,
  });

  final Widget child;
  final bool highlighted;
  final bool movable;
  final void Function(Offset delta) onMoved;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 400),
          decoration: BoxDecoration(
            color: highlighted ? const Color(0x331E88E5) : null,
            border: movable ? Border.all(color: const Color(0x331E88E5)) : null,
            borderRadius: BorderRadius.circular(4),
          ),
          child: child,
        ),
        if (movable)
          Positioned(
            left: -30,
            top: 0,
            child: _MoveHandle(onMoved: onMoved, onDelete: onDelete),
          ),
      ],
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
    return Transform.translate(
      offset: _drag,
      child: Column(
        children: [
          GestureDetector(
            onPanUpdate: (d) => setState(() => _drag += d.delta),
            onPanEnd: (_) {
              widget.onMoved(_drag);
              setState(() => _drag = Offset.zero);
            },
            child: const Padding(
              padding: EdgeInsets.all(3),
              child: Icon(Icons.open_with, size: 22, color: Colors.black45),
            ),
          ),
          GestureDetector(
            onTap: widget.onDelete,
            child: const Padding(
              padding: EdgeInsets.all(3),
              child: Icon(
                Icons.delete_outline,
                size: 22,
                color: Colors.black38,
              ),
            ),
          ),
        ],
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
  }

  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_Live old) => old.c != c;
}
