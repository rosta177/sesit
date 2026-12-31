import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart' show GoRouterHelper;
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../timeline/block_preview.dart';

/// Najde bloky, jejichž text obsahuje všechna slova dotazu.
/// Hledá se bez ohledu na diakritiku a velikost písmen, v zařízení.
List<Block> searchBlocks(List<Block> blocks, String query) {
  final words = normalizeForSearch(query)
      .split(' ')
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return const [];
  return [
    for (final b in blocks)
      if (words.every(b.searchText.contains)) b,
  ];
}

/// Hledání napříč všemi sešity: text, přepis rukopisu.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notebooks = ref.watch(notebooksProvider).value ?? const [];
    final byId = {for (final n in notebooks) n.id: n};
    final all = ref.watch(allBlocksProvider).value ?? const [];
    final results = searchBlocks(all, _query.text);

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.go('/')),
        title: TextField(
          controller: _query,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Hledat ve všech sešitech',
            border: InputBorder.none,
          ),
          onChanged: (_) => setState(() {}),
        ),
        actions: [
          if (_query.text.isNotEmpty)
            IconButton(
              tooltip: 'Smazat',
              icon: const Icon(Icons.close),
              onPressed: () => setState(_query.clear),
            ),
        ],
      ),
      body: _query.text.trim().isEmpty
          ? const Center(child: Text('Hledá se v textu a v přepisu rukopisu.'))
          : results.isEmpty
          ? const Center(child: Text('Nic nenalezeno.'))
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                      child: Text('Nalezeno: ${results.length}'),
                    ),
                    for (final b in results)
                      BlockEntryTile(block: b, notebook: byId[b.notebookId]),
                  ],
                ),
              ),
            ),
    );
  }
}
