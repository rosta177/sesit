import 'package:core/core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart' show GoRouterHelper;
import 'package:material_ui/material_ui.dart';

import '../../blocks/drawing_block.dart';
import '../../blocks/table_block.dart';
import '../../blocks/text_block.dart';
import '../../data/providers.dart';
import '../../ink/ink_controller.dart';
import '../notebooks/notebook_dialog.dart';

/// Smí v sešitu kreslit prst? Výchozí ne: prst roluje, kreslí pero a myš.
final fingerDrawsProvider = NotifierProvider<_FingerDraws, bool>(
  _FingerDraws.new,
);

class _FingerDraws extends Notifier<bool> {
  @override
  bool build() => false;
  void toggle() => state = !state;
}

/// Sešit: jeden dlouhý dokument z bloků pod sebou.
class NotebookScreen extends ConsumerStatefulWidget {
  const NotebookScreen({
    super.key,
    required this.notebookId,
    this.focusBlockId,
  });
  final String notebookId;

  /// Blok, na který se má sešit po otevření posunout (z přehledu, hledání).
  final String? focusBlockId;

  @override
  ConsumerState<NotebookScreen> createState() => _NotebookScreenState();
}

class _NotebookScreenState extends ConsumerState<NotebookScreen> {
  final _scroll = ScrollController();
  String? _focusBlockId;
  final _anchors = <String, GlobalKey>{};
  String? _highlightId;
  bool _scrolledToTarget = false;

  /// Posune seznam na blok. Seznam je líný, takže blok mimo obrazovku
  /// ještě nemusí existovat: nejdřív se skočí na odhadnutou polohu.
  void _scrollToBlock(String id, int index, int count, [int attempt = 0]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final ctx = _anchors[id]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.1,
          duration: const Duration(milliseconds: 300),
        );
        setState(() => _highlightId = id);
        Future.delayed(const Duration(seconds: 2), () {
          if (mounted) setState(() => _highlightId = null);
        });
        return;
      }
      if (attempt > 5) return;
      final max = _scroll.position.maxScrollExtent;
      _scroll.jumpTo(count <= 1 ? 0 : max * index / (count - 1));
      _scrollToBlock(id, index, count, attempt + 1);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _add(BlockType type, {String? after, String? before}) async {
    final paper = ref.read(notebookProvider(widget.notebookId))?.paper;
    final b = await ref
        .read(blockRepositoryProvider)
        .createBlock(
          notebookId: widget.notebookId,
          type: type,
          // Nová kresba dostane papír sešitu a dál si ho drží sama.
          data: switch (type) {
            BlockType.drawing when paper != null => {'paper': paper.name},
            BlockType.table => TableBlockView.emptyData(),
            _ => const {},
          },
          after: after,
          before: before,
        );
    setState(() => _focusBlockId = b.id);
    if (after == null && before == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(
            _scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final nb = ref.watch(notebookProvider(widget.notebookId));
    final blocks = ref.watch(blocksProvider(widget.notebookId));
    final fingerDraws = ref.watch(fingerDrawsProvider);
    final repo = ref.read(blockRepositoryProvider);

    if (nb == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Sešit nenalezen')),
      );
    }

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
          final target = widget.focusBlockId;
          if (target != null && !_scrolledToTarget) {
            final idx = list.indexWhere((b) => b.id == target);
            if (idx >= 0) {
              _scrolledToTarget = true;
              _scrollToBlock(target, idx, list.length);
            }
          }
          return ScrollConfiguration(
            // Pero seznam neroluje, aby šlo kreslit; roluje prst a kolečko myši.
            behavior: ScrollConfiguration.of(context).copyWith(
              dragDevices: {
                PointerDeviceKind.touch,
                PointerDeviceKind.trackpad,
              },
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: ReorderableListView.builder(
                  scrollController: _scroll,
                  buildDefaultDragHandles: false,
                  padding: const EdgeInsets.fromLTRB(4, 8, 8, 120),
                  itemCount: list.length,
                  onReorderItem: (from, to) {
                    if (to == from) return;
                    final rest = [...list]..removeAt(from);
                    final after = to == 0 ? null : rest[to - 1].order;
                    final before = to >= rest.length ? null : rest[to].order;
                    repo.moveBlock(list[from].id, after: after, before: before);
                  },
                  itemBuilder: (context, i) {
                    final b = list[i];
                    final next = i + 1 < list.length ? list[i + 1].order : null;
                    return _BlockRow(
                      key: ValueKey(b.id),
                      anchorKey: _anchors.putIfAbsent(b.id, GlobalKey.new),
                      highlighted: b.id == _highlightId,
                      index: i,
                      block: b,
                      paper: nb.paper,
                      fingerDraws: fingerDraws,
                      autofocus: b.id == _focusBlockId,
                      onChanged: (data) => repo.updateBlockData(b.id, data),
                      onDelete: () => repo.deleteBlock(b.id),
                      onInsertBelow: (type) =>
                          _add(type, after: b.order, before: next),
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Na úzkém telefonu se lišta dá posunout do strany.
              Flexible(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: () => _add(BlockType.text),
                        icon: const Icon(Icons.notes),
                        label: const Text('Text'),
                      ),
                      const SizedBox(width: 12),
                      FilledButton.tonalIcon(
                        onPressed: () => _add(BlockType.drawing),
                        icon: const Icon(Icons.draw_outlined),
                        label: const Text('Kresba'),
                      ),
                      const SizedBox(width: 12),
                      FilledButton.tonalIcon(
                        onPressed: () => _add(BlockType.table),
                        icon: const Icon(Icons.table_chart_outlined),
                        label: const Text('Tabulka'),
                      ),
                      const SizedBox(width: 12),
                      const _PenToolButton(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BlockRow extends StatelessWidget {
  const _BlockRow({
    super.key,
    required this.anchorKey,
    required this.highlighted,
    required this.index,
    required this.block,
    required this.paper,
    required this.fingerDraws,
    required this.autofocus,
    required this.onChanged,
    required this.onDelete,
    required this.onInsertBelow,
  });

  final GlobalKey anchorKey;
  final bool highlighted;
  final int index;
  final Block block;
  final Paper paper;
  final bool fingerDraws;
  final bool autofocus;
  final void Function(Map<String, Object?> data) onChanged;
  final VoidCallback onDelete;
  final void Function(BlockType type) onInsertBelow;

  @override
  Widget build(BuildContext context) {
    final Widget content = switch (block.type) {
      BlockType.text => TextBlockView(
        block: block,
        onChanged: onChanged,
        autofocus: autofocus,
      ),
      BlockType.table => TableBlockView(block: block, onChanged: onChanged),
      BlockType.drawing => DrawingBlockView(
        block: block,
        paper: paper,
        fingerDraws: fingerDraws,
        onChanged: onChanged,
      ),
      _ => Padding(
        padding: const EdgeInsets.all(8),
        child: Text('Blok typu ${block.type.name} zatím neumím zobrazit.'),
      ),
    };
    return AnimatedContainer(
      key: anchorKey,
      duration: const Duration(milliseconds: 400),
      decoration: BoxDecoration(
        color: highlighted ? const Color(0x331E88E5) : null,
        borderRadius: BorderRadius.circular(6),
      ),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ReorderableDragStartListener(
            index: index,
            child: const Padding(
              padding: EdgeInsets.fromLTRB(4, 8, 4, 8),
              child: Icon(
                Icons.drag_indicator,
                size: 20,
                color: Colors.black26,
              ),
            ),
          ),
          Expanded(child: content),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, size: 20, color: Colors.black38),
            onSelected: (v) => switch (v) {
              'text' => onInsertBelow(BlockType.text),
              'drawing' => onInsertBelow(BlockType.drawing),
              'table' => onInsertBelow(BlockType.table),
              'delete' => onDelete(),
              _ => null,
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'text', child: Text('Vložit text pod')),
              PopupMenuItem(value: 'drawing', child: Text('Vložit kresbu pod')),
              PopupMenuItem(value: 'table', child: Text('Vložit tabulku pod')),
              PopupMenuItem(value: 'delete', child: Text('Smazat blok')),
            ],
          ),
        ],
      ),
    );
  }
}

/// Barvy pera.
const penColors = <int>[
  0xFF1A1A1A,
  0xFF1E5BD8,
  0xFFD32F2F,
  0xFF2E7D32,
  0xFFF57C00,
  0xFF7B1FA2,
  0xFF6D4C41,
  0xFF9E9E9E,
];

/// Nástroje kresby s ikonou a názvem.
const drawTools = <(DrawTool, IconData, String)>[
  (DrawTool.pen, Icons.edit_outlined, 'Pero'),
  (DrawTool.line, Icons.horizontal_rule, 'Čára'),
  (DrawTool.arrow, Icons.arrow_right_alt, 'Šipka'),
  (DrawTool.rect, Icons.crop_square, 'Obdélník'),
  (DrawTool.circle, Icons.circle_outlined, 'Kružnice'),
  (DrawTool.eraser, Icons.cleaning_services_outlined, 'Guma'),
];

/// Tloušťky pera (logické pixely při středním tlaku).
const penWidths = <(double, String)>[
  (1.5, 'Tenká'),
  (2.5, 'Střední'),
  (5, 'Silná'),
];

/// Tlačítko s aktuální barvou pera, otevře výběr barvy a tloušťky.
class _PenToolButton extends ConsumerWidget {
  const _PenToolButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tool = ref.watch(inkToolProvider);
    return IconButton.filledTonal(
      tooltip: 'Barva a tloušťka pera',
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (_) => const _PenToolSheet(),
      ),
      icon: Icon(
        drawTools.firstWhere((d) => d.$1 == tool.tool).$2,
        color: Color(tool.color),
      ),
    );
  }
}

class _PenToolSheet extends ConsumerWidget {
  const _PenToolSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tool = ref.watch(inkToolProvider);
    final n = ref.read(inkToolProvider.notifier);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Nástroj'),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (t, icon, name) in drawTools)
                  ChoiceChip(
                    avatar: Icon(icon, size: 18),
                    label: Text(name),
                    selected: tool.tool == t,
                    onSelected: (_) => n.setTool(t),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            const Text('Barva pera'),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final c in penColors)
                  InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => n.setColor(c),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: c == tool.color
                              ? Theme.of(context).colorScheme.primary
                              : Colors.black12,
                          width: c == tool.color ? 4 : 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            const Text('Tloušťka'),
            const SizedBox(height: 12),
            SegmentedButton<double>(
              segments: [
                for (final (w, name) in penWidths)
                  ButtonSegment(
                    value: w,
                    label: Text(name),
                    icon: Container(
                      width: 18,
                      height: w * 1.4,
                      color: Color(tool.color),
                    ),
                  ),
              ],
              selected: {tool.width},
              onSelectionChanged: (s) => n.setWidth(s.first),
            ),
          ],
        ),
      ),
    );
  }
}
