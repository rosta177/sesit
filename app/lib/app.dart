import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'features/notebook/notebook_screen.dart';
import 'features/notebooks/notebooks_screen.dart';
import 'ink/pen_test_screen.dart';

final _router = GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (_, _) => const NotebooksScreen(),
      routes: [
        GoRoute(
          path: 'sesit/:id',
          builder: (_, state) =>
              NotebookScreen(notebookId: state.pathParameters['id']!),
        ),
        GoRoute(path: 'test-pera', builder: (_, _) => const PenTestScreen()),
      ],
    ),
  ],
);

class ZapisnikApp extends StatelessWidget {
  const ZapisnikApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Zápisník',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF1E88E5),
        useMaterial3: true,
      ),
      routerConfig: _router,
    );
  }
}
