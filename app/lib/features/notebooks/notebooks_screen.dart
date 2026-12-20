import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import 'notebook_dialog.dart';

/// Seznam sešitů s barevným označením.
class NotebooksScreen extends ConsumerWidget {
  const NotebooksScreen({super.key});

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final s = await showNotebookDialog(context);
    if (s == null) return;
    final nb = await ref
        .read(notebookRepositoryProvider)
        .createNotebook(
          title: s.title,
          color: s.color,
          paper: s.paper,
          background: s.background,
        );
    if (context.mounted) context.go('/sesit/${nb.id}');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notebooks = ref.watch(notebooksProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Zápisník'),
        actions: [
          IconButton(
            tooltip: 'Hledat',
            icon: const Icon(Icons.search),
            onPressed: () => context.go('/hledat'),
          ),
          TextButton.icon(
            onPressed: () => context.go('/prehled'),
            icon: const Icon(Icons.view_timeline_outlined),
            label: const Text('Přehled'),
          ),
          IconButton(
            tooltip: 'Test pera',
            icon: const Icon(Icons.speed_outlined),
            onPressed: () => context.go('/test-pera'),
          ),
        ],
      ),
      body: notebooks.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Chyba: $e')),
        data: (list) => list.isEmpty
            ? const Center(child: Text('Zatím žádný sešit. Založte první.'))
            : ListView(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                children: [
                  const _PrototypeNote(),
                  for (final nb in list) _NotebookTile(nb),
                ],
              ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _create(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Nový sešit'),
      ),
    );
  }
}

/// Číslo sestavení z GitHub Actions, aby šlo poznat nainstalovanou verzi.
const _build = String.fromEnvironment('BUILD_NUMBER', defaultValue: 'vývojové');

class _PrototypeNote extends StatelessWidget {
  const _PrototypeNote();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
    child: Text(
      'Prototyp, sestavení $_build. Data se zatím ukládají jen v tomto '
      'zařízení. Přihlášení Googlem a synchronizace přijdou s Firebase.',
      style: Theme.of(context).textTheme.bodySmall,
    ),
  );
}

class _NotebookTile extends ConsumerWidget {
  const _NotebookTile(this.nb);
  final Notebook nb;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(notebookRepositoryProvider);
    final d = nb.updatedAt;
    return Card(
      clipBehavior: Clip.antiAlias,
      color: nb.background == null ? null : Color(nb.background!),
      child: InkWell(
        onTap: () => context.go('/sesit/${nb.id}'),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 8, color: Color(nb.color)),
              Expanded(
                child: ListTile(
                  title: Text(nb.title),
                  subtitle: Text(
                    'Upraveno ${d.day}. ${d.month}. ${d.year} '
                    '${d.hour}:${d.minute.toString().padLeft(2, '0')}',
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) async {
                      if (v == 'edit') {
                        final s = await showNotebookDialog(
                          context,
                          initial: nb,
                        );
                        if (s == null) return;
                        await repo.updateNotebook(
                          nb.copyWith(
                            title: s.title,
                            color: s.color,
                            paper: s.paper,
                            background: () => s.background,
                          ),
                        );
                      } else if (v == 'delete') {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (c) => AlertDialog(
                            title: Text('Smazat sešit „${nb.title}“?'),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(c, false),
                                child: const Text('Zrušit'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(c, true),
                                child: const Text('Smazat'),
                              ),
                            ],
                          ),
                        );
                        if (ok ?? false) await repo.deleteNotebook(nb.id);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Vlastnosti')),
                      PopupMenuItem(value: 'delete', child: Text('Smazat')),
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
