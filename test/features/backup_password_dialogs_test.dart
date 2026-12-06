import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/backup/presentation/backup_password_dialogs.dart';

void main() {
  Future<void> pumpHost(
    WidgetTester tester,
    Future<void> Function(BuildContext context) onTap,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => onTap(context),
                child: const Text('Apri'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Apri'));
    await tester.pumpAndSettle();
  }

  testWidgets('nuova password: troppo corta e non coincidente sono rifiutate', (
    tester,
  ) async {
    BackupPasswordChoice? result;
    var closed = false;
    await pumpHost(tester, (context) async {
      result = await promptNewBackupPassword(context);
      closed = true;
    });

    await tester.enterText(
      find.byKey(const ValueKey('backup-new-password')),
      'corta',
    );
    await tester.tap(find.byKey(const ValueKey('backup-protect')));
    await tester.pumpAndSettle();
    expect(find.text('Almeno $kBackupPasswordMinLength caratteri.'), findsOne);
    expect(closed, isFalse);

    await tester.enterText(
      find.byKey(const ValueKey('backup-new-password')),
      'password-lunga',
    );
    await tester.enterText(
      find.byKey(const ValueKey('backup-confirm-password')),
      'password-diversa',
    );
    await tester.tap(find.byKey(const ValueKey('backup-protect')));
    await tester.pumpAndSettle();
    expect(find.text('Le due password non coincidono.'), findsOneWidget);
    expect(closed, isFalse);

    await tester.enterText(
      find.byKey(const ValueKey('backup-confirm-password')),
      'password-lunga',
    );
    await tester.tap(find.byKey(const ValueKey('backup-protect')));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(result?.password, 'password-lunga');
  });

  testWidgets('«Senza password» restituisce una scelta vuota', (tester) async {
    BackupPasswordChoice? result;
    await pumpHost(tester, (context) async {
      result = await promptNewBackupPassword(context);
    });
    await tester.tap(find.byKey(const ValueKey('backup-without-password')));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.password, isEmpty);
  });

  testWidgets('annullare l\'esportazione non restituisce alcuna scelta', (
    tester,
  ) async {
    BackupPasswordChoice? result = const BackupPasswordChoice('x');
    await pumpHost(tester, (context) async {
      result = await promptNewBackupPassword(context);
    });
    await tester.tap(find.text('Annulla'));
    await tester.pumpAndSettle();
    expect(result, isNull);
  });

  testWidgets('richiesta password: campo oscurato, conferma e annulla', (
    tester,
  ) async {
    String? result = 'iniziale';
    await pumpHost(tester, (context) async {
      result = await promptBackupPassword(context);
    });
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('backup-password-field')),
    );
    expect(field.obscureText, isTrue);

    await tester.enterText(
      find.byKey(const ValueKey('backup-password-field')),
      'segreta123',
    );
    await tester.tap(find.byKey(const ValueKey('backup-password-confirm')));
    await tester.pumpAndSettle();
    expect(result, 'segreta123');

    await tester.tap(find.text('Apri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Annulla'));
    await tester.pumpAndSettle();
    expect(result, isNull);
  });
}
