import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../constants/app_constants.dart';
import 'privacy_providers.dart';

/// Protegge l'intera app: se il blocco è attivo, all'avvio e dopo un'assenza
/// più lunga di [kAppLockGracePeriod] chiede l'autenticazione del telefono
/// prima di mostrare qualsiasi dato. Mentre l'app non è in primo piano copre
/// la schermata, così l'anteprima in «App recenti» non mostra peso o
/// pressione.
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate>
    with WidgetsBindingObserver {
  DateTime? _backgroundedAt;
  bool _covered = false;
  bool _authenticating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final enabled = ref.read(appLockEnabledProvider).valueOrNull ?? false;
    if (!enabled) {
      if (_covered) setState(() => _covered = false);
      return;
    }
    switch (state) {
      case AppLifecycleState.resumed:
        final since = _backgroundedAt;
        _backgroundedAt = null;
        if (since != null &&
            !_authenticating &&
            clock.now().difference(since) >= kAppLockGracePeriod) {
          ref.read(appLockedProvider.notifier).state = true;
        }
        setState(() => _covered = false);
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        setState(() => _covered = true);
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _backgroundedAt ??= clock.now();
        setState(() => _covered = true);
    }
  }

  Future<void> _unlock() async {
    if (_authenticating) return;
    _authenticating = true;
    try {
      // Con il blocco spento non si chiede nulla: si sblocca e basta.
      final enabled = await ref
          .read(appLockEnabledProvider.future)
          .catchError((Object _) => true);
      if (!enabled) {
        if (mounted) ref.read(appLockedProvider.notifier).state = false;
        return;
      }
      if (!mounted) return;
      final authenticator = ref.read(deviceAuthenticatorProvider);
      // Se il telefono non ha più alcun blocco, Forge non può chiedere nulla:
      // meglio non lasciare l'utente fuori dai propri dati.
      final ok =
          !await authenticator.isAvailable() ||
          await authenticator.authenticate(
            'Sblocca Forge per vedere i tuoi dati',
          );
      if (ok && mounted) {
        ref.read(appLockedProvider.notifier).state = false;
      }
    } finally {
      _authenticating = false;
      _backgroundedAt = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = ref.watch(appLockEnabledProvider).valueOrNull;
    // Con il blocco spento (o appena disattivato) non resta nulla da sbloccare.
    final locked = ref.watch(appLockedProvider) && enabled != false;
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        Positioned.fill(
          child: Offstage(offstage: locked, child: widget.child),
        ),
        if (locked) Positioned.fill(child: _LockScreen(onUnlock: _unlock)),
        if (!locked && _covered && enabled == true)
          const Positioned.fill(child: _PrivacyCover()),
      ],
    );
  }
}

class _PrivacyCover extends StatelessWidget {
  const _PrivacyCover();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      key: const ValueKey('privacy-cover'),
      color: scheme.surface,
      child: Center(
        child: Text(
          AppConstants.appName.toUpperCase(),
          style: Theme.of(context).textTheme.headlineMedium,
        ),
      ),
    );
  }
}

class _LockScreen extends StatefulWidget {
  const _LockScreen({required this.onUnlock});

  final Future<void> Function() onUnlock;

  @override
  State<_LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<_LockScreen> {
  @override
  void initState() {
    super.initState();
    // Richiesta automatica all'apertura; il pulsante resta per riprovare.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(widget.onUnlock());
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      key: const ValueKey('app-lock-screen'),
      color: scheme.surface,
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline, size: 56, color: scheme.primary),
                const SizedBox(height: 24),
                Text(
                  'Forge è bloccata',
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Usa l\'impronta, il volto o il codice del telefono per '
                  'vedere i tuoi dati.',
                  style: Theme.of(context).textTheme.bodyLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  key: const ValueKey('app-lock-unlock'),
                  onPressed: widget.onUnlock,
                  icon: const Icon(Icons.lock_open),
                  label: const Text('Sblocca'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
