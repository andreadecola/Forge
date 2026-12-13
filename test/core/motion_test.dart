import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/core/motion/confetti_burst.dart';
import 'package:forge/core/motion/motion_prefs.dart';
import 'package:forge/core/motion/motion_settings_card.dart';
import 'package:forge/core/motion/motion_widgets.dart';
import 'package:forge/data/database/database_provider.dart';

import '../features/exercise_test_fixtures.dart';

/// Animazioni brevi e finite: finiscono da sole, si spengono con
/// l'interruttore o con «Rimuovi animazioni» del telefono.
void main() {
  Widget wrap(Widget child, {bool animations = true, bool reduced = false}) =>
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: MotionPrefs(
            animations: animations,
            haptics: true,
            child: Scaffold(body: child),
          ),
        ),
      );

  testWidgets('contatore: sale fino al valore e si ferma', (tester) async {
    await tester.pumpWidget(wrap(const AnimatedCount(value: 12)));
    expect(find.text('0'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('12'), findsOneWidget);
  });

  testWidgets('animazioni spente: valore finale subito', (tester) async {
    await tester.pumpWidget(
      wrap(const AnimatedCount(value: 12), animations: false),
    );
    expect(find.text('12'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('«Rimuovi animazioni» del telefono vince sull\'impostazione', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(const AnimatedCount(value: 7), reduced: true));
    expect(find.text('7'), findsOneWidget);
  });

  testWidgets('entrata e coriandoli finiscono da soli', (tester) async {
    await tester.pumpWidget(
      wrap(
        const Stack(
          children: [
            Entrance(index: 3, child: Text('Card')),
            Positioned.fill(child: ConfettiBurst()),
          ],
        ),
      ),
    );
    expect(find.text('Card'), findsOneWidget);
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
    expect(find.byType(CustomPaint), findsWidgets);
  });

  testWidgets('traguardo: coriandoli sopra la schermata, poi spariscono', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => celebrate(context),
            child: const Text('Festa'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Festa'));
    await tester.pump();
    expect(find.byType(ConfettiBurst), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(ConfettiBurst), findsNothing);
  });

  testWidgets('coriandoli non partono ad animazioni spente', (tester) async {
    await tester.pumpWidget(wrap(const ConfettiBurst(), animations: false));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('cambio esercizio: il vecchio contenuto sparisce', (
    tester,
  ) async {
    Widget page(int i) =>
        wrap(SlideSwitcher(contentKey: i, child: Text('Esercizio $i')));
    await tester.pumpWidget(page(1));
    await tester.pumpWidget(page(2));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Esercizio 1'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Esercizio 1'), findsNothing);
    expect(find.text('Esercizio 2'), findsOneWidget);
  });

  testWidgets('Profilo: interruttori di animazioni e vibrazioni salvati', (
    tester,
  ) async {
    final database = memoryDatabase();
    addTearDown(database.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(database)],
        child: const MaterialApp(home: Scaffold(body: MotionSettingsCard())),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<SwitchListTile>(
            find.byKey(const ValueKey('motion-animations')),
          )
          .value,
      isTrue,
    );

    await tester.tap(find.byKey(const ValueKey('motion-animations')));
    await tester.tap(find.byKey(const ValueKey('motion-haptics')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();

    final dao = database.appSettingsDao;
    expect(
      await tester.runAsync(() => dao.getValue(MotionKeys.animations)),
      '0',
    );
    expect(await tester.runAsync(() => dao.getValue(MotionKeys.haptics)), '0');
    expect(
      tester
          .widget<SwitchListTile>(
            find.byKey(const ValueKey('motion-animations')),
          )
          .value,
      isFalse,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });
}
