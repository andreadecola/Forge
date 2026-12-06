import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/app.dart';
import 'package:forge/core/privacy/privacy_providers.dart';
import 'package:forge/data/database/app_database.dart';
import 'package:forge/data/database/database_provider.dart';
import 'package:forge/data/repositories/body_metrics_repository_impl.dart';
import 'package:forge/data/repositories/forge_providers.dart';
import 'package:forge/data/repositories/profile_repository_impl.dart';
import 'package:forge/domain/entities/body_measurement.dart';
import 'package:forge/domain/services/clock.dart';

import 'exercise_test_fixtures.dart';

class _FixedClock implements Clock {
  @override
  DateTime now() => DateTime(2026, 12, 6, 12);
}

class _Authenticator implements DeviceAuthenticator {
  bool available = true;
  bool allow = true;
  int prompts = 0;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<bool> authenticate(String reason) async {
    prompts++;
    return allow;
  }
}

void main() {
  late AppDatabase database;
  late _Authenticator authenticator;

  setUp(() async {
    database = memoryDatabase();
    await seedAppWith(database);
    final profile = (await ProfileRepositoryImpl(
      database.userProfileDao,
    ).getCurrentProfile())!;
    await BodyMetricsRepositoryImpl(
      database.bodyMeasurementsDao,
    ).addMeasurement(
      BodyMeasurement(
        profileId: profile.id!,
        measuredAt: DateTime(2026, 12, 5),
        weightKg: 78.4,
      ),
    );
    authenticator = _Authenticator();
  });

  tearDown(() => database.close());

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          clockProvider.overrideWithValue(_FixedClock()),
          deviceAuthenticatorProvider.overrideWithValue(authenticator),
        ],
        child: const ForgeApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Tocca e lascia scorrere un po' di tempo reale: le scritture su SQLite
  /// non avanzano nel tempo simulato dei widget test.
  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  }

  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  /// Porta la card del peso sotto la barra superiore, così il tocco la colpisce.
  Future<void> scrollToHealth(WidgetTester tester) async {
    await scrollTo(tester, find.text('Peso attuale'));
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 250));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Home: peso e dati di salute nascosti per impostazione predefinita',
    (tester) async {
      await pumpApp(tester);
      await scrollTo(tester, find.text('Peso attuale'));

      expect(find.text('78.4 kg'), findsNothing);
      expect(find.text('••••'), findsWidgets);
      expect(find.byTooltip('Mostra i dati'), findsOneWidget);

      // I dettagli restano mascherati anche una volta aperti.
      await tapAndSettle(tester, find.text('Mostra dettagli'));
      expect(find.textContaining('kcal/giorno'), findsNothing);
      expect(find.text('BMI'), findsOneWidget);
      await dispose(tester);
    },
  );

  testWidgets('Home: l\'occhio mostra i valori e la scelta resta salvata', (
    tester,
  ) async {
    await pumpApp(tester);
    await scrollToHealth(tester);

    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('health-toggle-visibility')),
    );
    expect(find.text('78.4 kg'), findsOneWidget);
    expect(find.byTooltip('Nascondi i dati'), findsOneWidget);
    expect(
      await tester.runAsync(
        () => database.appSettingsDao.getValue(PrivacyKeys.hideSensitiveValues),
      ),
      '0',
    );

    // Riaprendo l'app il valore resta visibile.
    await dispose(tester);
    await pumpApp(tester);
    await scrollToHealth(tester);
    expect(find.text('78.4 kg'), findsOneWidget);

    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('health-toggle-visibility')),
    );
    expect(find.text('78.4 kg'), findsNothing);
    await dispose(tester);
  });

  testWidgets('Home: niente scorciatoie duplicate né card «Azioni rapide»', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(find.text('Azioni rapide'), findsNothing);
    expect(find.text('La tua settimana'), findsNothing);
    await scrollTo(tester, find.byKey(const ValueKey('home-equipment')));
    expect(find.text('Attrezzatura'), findsOneWidget);
    await dispose(tester);
  });

  Future<void> openProfile(WidgetTester tester) async {
    await tapAndSettle(tester, find.text('Profilo'));
  }

  testWidgets('Profilo: il blocco si attiva solo dopo l\'autenticazione', (
    tester,
  ) async {
    await pumpApp(tester);
    await openProfile(tester);
    final toggle = find.byKey(const ValueKey('privacy-app-lock'));
    await scrollTo(tester, toggle);

    authenticator.allow = false;
    await tapAndSettle(tester, toggle);
    expect(authenticator.prompts, 1);
    expect(
      await tester.runAsync(
        () => database.appSettingsDao.getValue(PrivacyKeys.appLockEnabled),
      ),
      isNull,
    );

    authenticator.allow = true;
    await tapAndSettle(tester, toggle);
    expect(
      await tester.runAsync(
        () => database.appSettingsDao.getValue(PrivacyKeys.appLockEnabled),
      ),
      '1',
    );

    // Per disattivarlo serve di nuovo l'autenticazione.
    authenticator.allow = false;
    await tapAndSettle(tester, toggle);
    expect(
      await tester.runAsync(
        () => database.appSettingsDao.getValue(PrivacyKeys.appLockEnabled),
      ),
      '1',
    );
    authenticator.allow = true;
    await tapAndSettle(tester, toggle);
    expect(
      await tester.runAsync(
        () => database.appSettingsDao.getValue(PrivacyKeys.appLockEnabled),
      ),
      '0',
    );
    await dispose(tester);
  });

  testWidgets('Profilo: senza blocco schermo sul telefono spiega cosa fare', (
    tester,
  ) async {
    authenticator.available = false;
    await pumpApp(tester);
    await openProfile(tester);
    final toggle = find.byKey(const ValueKey('privacy-app-lock'));
    await scrollTo(tester, toggle);
    await tapAndSettle(tester, toggle);
    expect(find.textContaining('imposta prima un codice'), findsOneWidget);
    expect(authenticator.prompts, 0);
    expect(
      await tester.runAsync(
        () => database.appSettingsDao.getValue(PrivacyKeys.appLockEnabled),
      ),
      isNull,
    );
    await dispose(tester);
  });

  testWidgets('Profilo: «Chiudi app» non si presenta più come logout', (
    tester,
  ) async {
    await pumpApp(tester);
    await openProfile(tester);
    expect(find.byTooltip('Chiudi app'), findsOneWidget);
    expect(find.byTooltip('Esci'), findsNothing);
    expect(find.byIcon(Icons.logout), findsNothing);
    await dispose(tester);
  });
}
