import 'package:clock/clock.dart' as pkg_clock;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/core/privacy/app_lock_gate.dart';
import 'package:forge/core/privacy/privacy_providers.dart';
import 'package:forge/data/database/app_database.dart';
import 'package:forge/data/database/database_provider.dart';

import 'exercise_test_fixtures.dart';

class _FakeAuthenticator implements DeviceAuthenticator {
  bool available = true;
  bool allow = false;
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
  late _FakeAuthenticator authenticator;

  setUp(() {
    database = memoryDatabase();
    authenticator = _FakeAuthenticator();
  });

  tearDown(() => database.close());

  Future<void> pumpGate(
    WidgetTester tester, {
    bool lockEnabled = true,
    bool startLocked = true,
  }) async {
    await tester.runAsync(
      () => database.appSettingsDao.setValue(
        PrivacyKeys.appLockEnabled,
        lockEnabled ? '1' : '0',
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          deviceAuthenticatorProvider.overrideWithValue(authenticator),
          appLockedProvider.overrideWith((ref) => startLocked),
        ],
        child: MaterialApp(
          builder: (context, child) => AppLockGate(child: child!),
          home: const Scaffold(body: Text('Dati segreti')),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> closeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  }

  testWidgets('app bloccata: i dati non sono visibili, si vede il blocco', (
    tester,
  ) async {
    await tester.runAsync(() async {});
    await pumpGate(tester);
    expect(find.byKey(const ValueKey('app-lock-screen')), findsOneWidget);
    expect(find.text('Dati segreti'), findsNothing);
    expect(authenticator.prompts, 1, reason: 'richiesta automatica');
    await closeApp(tester);
  });

  testWidgets('autenticazione riuscita: i dati compaiono', (tester) async {
    authenticator.allow = true;
    await pumpGate(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('app-lock-screen')), findsNothing);
    expect(find.text('Dati segreti'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('autenticazione negata, poi riuscita con «Sblocca»', (
    tester,
  ) async {
    await pumpGate(tester);
    await tester.pumpAndSettle();
    expect(find.text('Dati segreti'), findsNothing);

    authenticator.allow = true;
    await tester.tap(find.byKey(const ValueKey('app-lock-unlock')));
    await tester.pumpAndSettle();
    expect(find.text('Dati segreti'), findsOneWidget);
    expect(authenticator.prompts, 2);
    await closeApp(tester);
  });

  testWidgets('telefono senza blocco schermo: non si resta chiusi fuori', (
    tester,
  ) async {
    authenticator.available = false;
    await pumpGate(tester);
    await tester.pumpAndSettle();
    expect(find.text('Dati segreti'), findsOneWidget);
    expect(authenticator.prompts, 0);
    await closeApp(tester);
  });

  testWidgets('blocco disattivato: nessuna schermata di blocco', (
    tester,
  ) async {
    await pumpGate(tester, lockEnabled: false);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('app-lock-screen')), findsNothing);
    expect(find.text('Dati segreti'), findsOneWidget);
    expect(authenticator.prompts, 0);
    await closeApp(tester);
  });

  testWidgets(
    'in background l\'anteprima è coperta, al ritorno torna visibile',
    (tester) async {
      await pumpGate(tester, startLocked: false);
      expect(find.byKey(const ValueKey('privacy-cover')), findsNothing);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(find.byKey(const ValueKey('privacy-cover')), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.byKey(const ValueKey('privacy-cover')), findsNothing);
      expect(find.text('Dati segreti'), findsOneWidget);
      await closeApp(tester);
    },
  );

  testWidgets('breve assenza: nessun blocco; assenza lunga: si blocca', (
    tester,
  ) async {
    var now = DateTime(2026, 12, 6, 10);
    final fakeClock = pkg_clock.Clock(() => now);
    await pumpGate(tester, startLocked: false);

    Future<void> background(Duration away) async {
      pkg_clock.withClock(fakeClock, () {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      });
      await tester.pump();
      now = now.add(away);
      pkg_clock.withClock(fakeClock, () {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
      });
      await tester.pump();
    }

    await background(const Duration(seconds: 20));
    expect(find.byKey(const ValueKey('app-lock-screen')), findsNothing);
    expect(find.text('Dati segreti'), findsOneWidget);

    await background(kAppLockGracePeriod + const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('app-lock-screen')), findsOneWidget);
    expect(find.text('Dati segreti'), findsNothing);
    await closeApp(tester);
  });
}
