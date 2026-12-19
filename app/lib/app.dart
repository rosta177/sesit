import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'features/notebook/notebook_screen.dart';
import 'features/notebooks/notebooks_screen.dart';
import 'features/search/search_screen.dart';
import 'features/timeline/timeline_screen.dart';
import 'ink/pen_test_screen.dart';

GoRouter _createRouter() => GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (_, _) => const NotebooksScreen(),
      routes: [
        GoRoute(
          path: 'sesit/:id',
          builder: (_, state) => NotebookScreen(
            notebookId: state.pathParameters['id']!,
            focusBlockId: state.uri.queryParameters['blok'],
          ),
        ),
        GoRoute(path: 'prehled', builder: (_, _) => const TimelineScreen()),
        GoRoute(path: 'hledat', builder: (_, _) => const SearchScreen()),
        GoRoute(path: 'test-pera', builder: (_, _) => const PenTestScreen()),
      ],
    ),
  ],
);

class ZapisnikApp extends StatefulWidget {
  const ZapisnikApp({super.key});

  @override
  State<ZapisnikApp> createState() => _ZapisnikAppState();
}

class _ZapisnikAppState extends State<ZapisnikApp> {
  final _router = _createRouter();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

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
