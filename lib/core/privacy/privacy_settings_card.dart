import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'privacy_providers.dart';

/// Preferenze di privacy nel Profilo: blocco dell'app con l'autenticazione
/// del telefono e dati di salute nascosti nella Home.
class PrivacySettingsCard extends ConsumerWidget {
  const PrivacySettingsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lockEnabled = ref.watch(appLockEnabledProvider).valueOrNull ?? false;
    final hideValues =
        ref.watch(hideSensitiveValuesProvider).valueOrNull ?? true;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Privacy e sicurezza',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            const Text(
              'Peso e pressione sono dati sanitari: restano sul telefono e '
              'puoi proteggerli.',
            ),
            SwitchListTile(
              key: const ValueKey('privacy-app-lock'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Blocca l\'app'),
              subtitle: const Text(
                'Chiede impronta, volto o codice del telefono all\'apertura '
                'e dopo un minuto in background. Nasconde l\'anteprima in '
                'App recenti.',
              ),
              value: lockEnabled,
              onChanged: (value) => _toggleLock(context, ref, value),
            ),
            SwitchListTile(
              key: const ValueKey('privacy-hide-values'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Nascondi i dati di salute nella Home'),
              subtitle: const Text(
                'Peso, variazione, BMI e pressione compaiono solo quando '
                'tocchi l\'occhio.',
              ),
              value: hideValues,
              onChanged: (value) => ref
                  .read(privacySettingsServiceProvider)
                  .setHideSensitiveValues(value),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleLock(
    BuildContext context,
    WidgetRef ref,
    bool enable,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final authenticator = ref.read(deviceAuthenticatorProvider);
    if (!await authenticator.isAvailable()) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Per usare il blocco imposta prima un codice, una sequenza o '
              'un\'impronta nelle impostazioni del telefono.',
            ),
          ),
        );
      return;
    }
    // Si conferma l'identità sia per attivare (per non restare chiusi fuori)
    // sia per disattivare (per non farlo fare a chi ha il telefono in mano).
    final ok = await authenticator.authenticate(
      enable
          ? 'Conferma per attivare il blocco di Forge'
          : 'Conferma per disattivare il blocco di Forge',
    );
    if (!ok) return;
    await ref.read(privacySettingsServiceProvider).setAppLockEnabled(enable);
  }
}
