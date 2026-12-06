import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/privacy/privacy_providers.dart';
import 'data/repositories/catalog_providers.dart';
import 'features/notifications/application/notification_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Un unico container condiviso con l'app, così il seed del catalogo usa la
  // stessa istanza di database della UI.
  final container = ProviderContainer();

  // Se il blocco è attivo l'app parte già bloccata: nessun dato compare
  // nemmeno per un frame. Se la lettura fallisce si parte sbloccati, per non
  // lasciare l'utente fuori dai propri dati.
  try {
    if (await container
        .read(privacySettingsServiceProvider)
        .isAppLockEnabled()) {
      container.read(appLockedProvider.notifier).state = true;
    }
  } catch (error) {
    debugPrint('Lettura del blocco app non riuscita: $error');
  }

  // Prepara plugin, timezone e channel senza richiedere permessi né
  // schedulare reminder. Un errore non blocca l'avvio di Forge.
  container.read(notificationTapCoordinatorProvider).start();
  unawaited(container.read(notificationBootstrapProvider.future));
  unawaited(container.read(notificationLifecycleCoordinatorProvider).startup());

  // Bootstrap del catalogo: idempotente e asincrono. Non blocca la UI (che
  // parte subito); gli errori vengono gestiti esplicitamente (log), non
  // ingoiati in silenzio.
  unawaited(_bootstrapCatalog(container));

  runApp(
    UncontrolledProviderScope(container: container, child: const ForgeApp()),
  );
}

Future<void> _bootstrapCatalog(ProviderContainer container) async {
  try {
    final result = await container.read(catalogBootstrapProvider.future);
    debugPrint(
      result.alreadyImported
          ? result.images == 0
                ? 'Catalogo già importato: nessuna modifica.'
                : 'Catalogo già importato: aggiornati ${result.images} riferimenti immagine.'
          : 'Catalogo importato: ${result.exercises} esercizi.',
    );
  } catch (error, stackTrace) {
    debugPrint('Errore durante il bootstrap del catalogo: $error');
    debugPrintStack(stackTrace: stackTrace);
  }
}
