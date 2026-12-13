import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/app.dart';
import 'package:forge/data/database/app_database.dart';
import 'package:forge/data/database/database_provider.dart';
import 'package:forge/data/repositories/forge_providers.dart';
import 'package:forge/domain/services/clock.dart';
import 'package:forge/features/fasting/application/fasting_providers.dart';
import 'package:forge/features/notifications/application/notification_bootstrap_service.dart';
import 'package:forge/features/notifications/application/notification_providers.dart';

import 'exercise_test_fixtures.dart';

class _FixedClock implements Clock {
  @override
  DateTime now() => DateTime(2026, 12, 13, 12);
}

void main() {
  late AppDatabase database;

  setUp(() async {
    database = memoryDatabase();
    await seedAppWith(database);
  });

  tearDown(() => database.close());

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          clockProvider.overrideWithValue(_FixedClock()),
          notificationBootstrapProvider.overrideWith(
            (ref) async => const NotificationBootstrapResult.unavailable(),
          ),
        ],
        child: const ForgeApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Le scritture su SQLite non avanzano nel tempo simulato dei widget test.
  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  }

  testWidgets('Home: avviso iniziale, avvio 16:8 e fine del digiuno', (
    tester,
  ) async {
    await pumpApp(tester);
    final start = find.byKey(const ValueKey('fasting-home-start'));
    await scrollTo(tester, start);
    expect(find.text('Nessun digiuno in corso.'), findsOneWidget);
    expect(find.text('Inizia digiuno 16:8'), findsOneWidget);

    // Primo avvio: avviso di sicurezza.
    await tapAndSettle(tester, start);
    expect(find.byKey(const ValueKey('fasting-safety-dialog')), findsOneWidget);
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('fasting-safety-accept')),
    );

    final active = await tester.runAsync(
      () => database.digiuniDao.getActive(1),
    );
    expect(active, isNotNull);
    expect(active!.durataObiettivoMinuti, 16 * 60);
    expect(
      await tester.runAsync(
        () =>
            database.appSettingsDao.getValue(FastingKeys.safetyNoticeAccepted),
      ),
      '1',
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('fasting-elapsed')), findsOneWidget);
    expect(find.textContaining('Finisce'), findsOneWidget);

    // Fine anticipata: chiede conferma e salva come interrotto.
    await tapAndSettle(tester, find.byKey(const ValueKey('fasting-home-end')));
    await tapAndSettle(
      tester,
      find.byKey(const ValueKey('fasting-end-confirm')),
    );
    expect(
      await tester.runAsync(() => database.digiuniDao.getActive(1)),
      isNull,
    );
    await dispose(tester);
  });
}
