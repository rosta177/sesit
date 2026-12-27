import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/local_store.dart';
import 'data/providers.dart';
import 'data/store_backend.dart';

const _build = String.fromEnvironment('BUILD_NUMBER', defaultValue: 'vývojové');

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

  @override
  void initState() {
    super.initState();
    _checkCrash();
  }

  /// Hlášení o minulém pádu. Ukáže se ještě před načtením zápisů, aby šlo
  /// zkopírovat, i kdyby aplikaci shazovalo právě načítání.
  String? _crash;

  Future<void> _checkCrash() async {
    final parts = <String>[];
    try {
      final log = await widget.backend.takeErrorLog();
      if (log != null) parts.add(log);
    } catch (_) {}
    if (parts.isEmpty) {
      await _open();
      return;
    }
    try {
      parts.add(await widget.backend.describe());
    } catch (_) {}
    parts.add('Sestavení $_build');
    if (mounted) setState(() => _crash = parts.join('\n\n'));
  }

  void _openWithoutData() {
    setState(() {
      _crash = null;
      _store = LocalStore.inMemory();
    });
  }

  Future<void> _open() async {
    setState(() {
      _error = null;
      _crash = null;
    });
    try {
      final store = await LocalStore.open(backend: widget.backend);
      if (!mounted) return;
      setState(() {
        _store = store;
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
    if (store != null) {
      return ProviderScope(
        overrides: [localStoreProvider.overrideWithValue(store)],
        child: const ZapisnikApp(),
      );
    }
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: _crash != null
              ? _Report(
                  title: 'Zápisník minule spadl',
                  text:
                      'Zápisy v zařízení zůstaly beze změny. Zkopírujte '
                      'prosím hlášení níže a pošlete ho. Pak zkuste zápisy '
                      'načíst; kdyby aplikace znovu spadla, otevřete ji '
                      'bez zápisů.',
                  report: _crash!,
                  action: 'Načíst zápisy',
                  onAction: _open,
                  secondary: 'Otevřít bez zápisů',
                  onSecondary: _openWithoutData,
                )
              : _error != null
              ? _Report(
                  title: 'Zápisník se nepodařilo otevřít',
                  text:
                      'Zápisy v zařízení zůstaly beze změny. Zkopírujte prosím '
                      'hlášení níže a pošlete ho.',
                  report: '$_error\n$_stack\n\nSestavení $_build',
                  action: 'Zkusit znovu',
                  onAction: _open,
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
    this.secondary,
    this.onSecondary,
  });

  final String title;
  final String text;
  final String report;
  final String action;
  final VoidCallback onAction;
  final String? secondary;
  final VoidCallback? onSecondary;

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
              if (secondary != null)
                TextButton(onPressed: onSecondary, child: Text(secondary!)),
            ],
          ),
        ],
      ),
    );
  }
}
