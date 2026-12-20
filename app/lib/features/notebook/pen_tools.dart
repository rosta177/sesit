import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../../ink/ink_controller.dart';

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
  (DrawTool.highlighter, Icons.border_color_outlined, 'Zvýrazňovač'),
  (DrawTool.text, Icons.title, 'Text'),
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
class PenToolButton extends ConsumerWidget {
  const PenToolButton({super.key});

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
      icon: Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: Color(tool.color),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
        ),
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
