import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart' show GoRouterHelper;
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import 'block_preview.dart';

const _czDays = [
  'pondělí',
  'úterý',
  'středa',
  'čtvrtek',
  'pátek',
  'sobota',
  'neděle',
];

String dayLabel(DateTime d, DateTime now) {
  final day = DateTime(d.year, d.month, d.day);
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(day).inDays;
  final date = '${_czDays[d.weekday - 1]} ${d.day}. ${d.month}. ${d.year}';
  if (diff == 0) return 'Dnes, $date';
  if (diff == 1) return 'Včera, $date';
  return date[0].toUpperCase() + date.substring(1);
}

enum _Period {
  all('Vše', null),
  week('7 dní', 7),
  month('30 dní', 30),
  year('Rok', 365);

  const _Period(this.label, this.days);
  final String label;
  final int? days;
}

/// Chronologický přehled: bloky ze všech sešitů podle data vzniku,
/// seskupené po dnech (specifikace, Chronologický přehled).
class TimelineScreen extends ConsumerStatefulWidget {
  const TimelineScreen({super.key});

  @override
  ConsumerState<TimelineScreen> createState() => _TimelineScreenState();
}

class _TimelineScreenState extends ConsumerState<TimelineScreen> {
  /// Vybrané sešity, prázdná množina = všechny.
  final Set<String> _selected = {};
  _Period _period = _Period.all;

  @override
  Widget build(BuildContext context) {
    final notebooks = ref.watch(notebooksProvider).value ?? const [];
    final byId = {for (final n in notebooks) n.id: n};
    final blocks = ref.watch(allBlocksProvider);
    final now = DateTime.now();

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.go('/')),
        title: const Text('Přehled'),
        actions: [
          PopupMenuButton<_Period>(
            tooltip: 'Období',
            initialValue: _period,
            onSelected: (p) => setState(() => _period = p),
            itemBuilder: (_) => [
              for (final p in _Period.values)
                PopupMenuItem(value: p, child: Text(p.label)),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  const Icon(Icons.date_range_outlined),
                  const SizedBox(width: 4),
                  Text(_period.label),
                ],
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (notebooks.length > 1)
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                children: [
                  for (final n in notebooks)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        avatar: CircleAvatar(backgroundColor: Color(n.color)),
                        label: Text(n.title),
                        selected: _selected.contains(n.id),
                        onSelected: (v) => setState(
                          () =>
                              v ? _selected.add(n.id) : _selected.remove(n.id),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: blocks.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Chyba: $e')),
              data: (all) {
                final since = _period.days == null
                    ? null
                    : now.subtract(Duration(days: _period.days!));
                final list = [
                  for (final b in all)
                    if ((_selected.isEmpty ||
                            _selected.contains(b.notebookId)) &&
                        (since == null || b.createdAt.isAfter(since)) &&
                        !_isEmpty(b))
                      b,
                ];
                if (list.isEmpty) {
                  return const Center(child: Text('Žádné záznamy.'));
                }
                final items = <Object>[];
                String? lastDay;
                for (final b in list) {
                  final label = dayLabel(b.createdAt, now);
                  if (label != lastDay) items.add(label);
                  lastDay = label;
                  items.add(b);
                }
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 900),
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 32),
                      itemCount: items.length,
                      itemBuilder: (context, i) {
                        final it = items[i];
                        if (it is String) {
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
                            child: Text(
                              it,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          );
                        }
                        final b = it as Block;
                        return BlockEntryTile(
                          block: b,
                          notebook: byId[b.notebookId],
                        );
                      },
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Prázdné bloky (nový text bez obsahu, prázdná kresba) přehled nezaplevelí.
  static bool _isEmpty(Block b) => switch (b.type) {
    BlockType.text => b.text.trim().isEmpty,
    BlockType.drawing =>
      ((b.data['strokes'] as List?)?.isEmpty ?? true) &&
          ((b.data['shapes'] as List?)?.isEmpty ?? true),
    BlockType.table => ((b.data['cells'] as Map?)?.isEmpty ?? true),
    _ => false,
  };
}
