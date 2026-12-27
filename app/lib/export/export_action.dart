import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../data/providers.dart';
import 'export_data.dart';
import 'export_docx.dart';
import 'export_pdf.dart';

enum ExportFormat { pdf, docx }

/// Nabídne export sešitu do PDF nebo Wordu a soubor pošle přes systémové
/// sdílení (uložit do souborů, Disk, e-mail…).
Future<void> showExportSheet(
  BuildContext context,
  WidgetRef ref,
  Notebook nb,
  List<Block> blocks,
) async {
  final format = await showModalBottomSheet<ExportFormat>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ListTile(title: Text('Exportovat sešit')),
          ListTile(
            leading: const Icon(Icons.picture_as_pdf_outlined),
            title: const Text('PDF'),
            subtitle: const Text('Vypadá jako stránka v aplikaci'),
            onTap: () => Navigator.pop(context, ExportFormat.pdf),
          ),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('Word (.docx)'),
            subtitle: const Text('Text a tabulky k dalším úpravám'),
            onTap: () => Navigator.pop(context, ExportFormat.docx),
          ),
        ],
      ),
    ),
  );
  if (format == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(const SnackBar(content: Text('Připravuji export…')));
  try {
    final data = await ExportData.load(
      nb,
      blocks,
      ref.read(mediaStoreProvider),
    );
    final name = _fileName(nb.title);
    final XFile file;
    switch (format) {
      case ExportFormat.pdf:
        file = XFile.fromData(
          await exportPdf(data),
          mimeType: 'application/pdf',
          name: '$name.pdf',
        );
      case ExportFormat.docx:
        file = XFile.fromData(
          await exportDocx(data),
          mimeType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
          name: '$name.docx',
        );
    }
    messenger.hideCurrentSnackBar();
    await SharePlus.instance.share(
      ShareParams(
        files: [file],
        fileNameOverrides: [file.name],
        title: nb.title,
      ),
    );
  } catch (e) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Export se nepovedl: $e')));
  }
}

String _fileName(String title) {
  final s = title.trim().replaceAll(RegExp(r'[\\/:*?"<>|]+'), '-');
  return s.isEmpty ? 'sesit' : s;
}
