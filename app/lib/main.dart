import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/local_store.dart';
import 'data/providers.dart';
import 'data/store_backend.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final backend = StoreBackend();
  void log(Object error, StackTrace? stack) {
    unawaited(
      backend.appendErrorLog('$error\n$stack').catchError((Object _) {}),
    );
  }

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    log(details.exception, details.stack);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    log(error, stack);
    return true;
  };
  runApp(StartupGate(backend: backend));
}

/// Načte data a teprve pak ukáže aplikaci. Když se načtení nepovede,
/// ukáže chybu místo zavření aplikace, data v zařízení nechá beze změny.
class StartupGate extends StatefulWidget {
  const StartupGate({super.key, required this.backend});

  final StoreBackend backend;

  @override
  State<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<StartupGate> {
  LocalStore? _store;
  Object? _error;
  StackTrace? _stack;
  String? _previousLog;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    setState(() => _error = null);
    try {
      String? previous;
      try {
        previous = await widget.backend.takeErrorLog();
      } catch (_) {}
      final store = await LocalStore.open(backend: widget.backend);
      if (!mounted) return;
      setState(() {
        _store = store;
        _previousLog = previous;
      });
    } catch (e, s) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _stack = s;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = _store;
    if (store != null && _previousLog == null) {
      return ProviderScope(
        overrides: [localStoreProvider.overrideWithValue(store)],
        child: const ZapisnikApp(),
      );
    }
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: _error != null
              ? _Report(
                  title: 'Zápisník se nepodařilo otevřít',
                  text:
                      'Zápisy v zařízení zůstaly beze změny. Zkopírujte prosím '
                      'hlášení níže a pošlete ho.',
                  report: '$_error\n$_stack',
                  action: 'Zkusit znovu',
                  onAction: _open,
                )
              : _previousLog != null
              ? _Report(
                  title: 'Při minulém použití nastala chyba',
                  text:
                      'Aplikace si ji zapsala. Zkopírujte prosím hlášení '
                      'a pošlete ho, pomůže to chybu opravit.',
                  report: _previousLog!,
                  action: 'Pokračovat',
                  onAction: () => setState(() => _previousLog = null),
                )
              : const Center(child: CircularProgressIndicator()),
        ),
      ),
    );
  }
}

class _Report extends StatelessWidget {
  const _Report({
    required this.title,
    required this.text,
    required this.report,
    required this.action,
    required this.onAction,
  });

  final String title;
  final String text;
  final String report;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(text),
          const SizedBox(height: 16),
          Expanded(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              color: theme.colorScheme.surfaceContainerHighest,
              child: SingleChildScrollView(
                child: SelectableText(
                  report,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.copy),
                label: const Text('Zkopírovat hlášení'),
                onPressed: () => Clipboard.setData(ClipboardData(text: report)),
              ),
              FilledButton(onPressed: onAction, child: Text(action)),
            ],
          ),
        ],
      ),
    );
  }
}
