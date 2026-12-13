import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database/database_provider.dart';

/// Chiavi delle preferenze su animazioni e vibrazioni (impostazioni locali,
/// non nel backup). Valore `'0'` = spento; assente = acceso.
abstract final class MotionKeys {
  static const animations = 'motionAnimations';
  static const haptics = 'motionHaptics';
}

final motionAnimationsSettingProvider = StreamProvider<bool>((ref) {
  return ref
      .watch(databaseProvider)
      .appSettingsDao
      .watchValue(MotionKeys.animations)
      .map((v) => v != '0');
});

final motionHapticsSettingProvider = StreamProvider<bool>((ref) {
  return ref
      .watch(databaseProvider)
      .appSettingsDao
      .watchValue(MotionKeys.haptics)
      .map((v) => v != '0');
});

Future<void> saveMotionSetting(WidgetRef ref, String key, bool on) =>
    ref.read(databaseProvider).appSettingsDao.setValue(key, on ? '1' : '0');

/// Preferenze di movimento disponibili a tutto l'albero dei widget.
///
/// Le animazioni restano spente anche se il telefono chiede di ridurle
/// (impostazione di accessibilità «Rimuovi animazioni»).
class MotionPrefs extends InheritedWidget {
  const MotionPrefs({
    required this.animations,
    required this.haptics,
    required super.child,
    super.key,
  });

  final bool animations;
  final bool haptics;

  static MotionPrefs? _of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MotionPrefs>();

  /// `true` se le animazioni vanno mostrate.
  static bool animate(BuildContext context) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return !reduced && (_of(context)?.animations ?? true);
  }

  static bool hapticsOn(BuildContext context) => _of(context)?.haptics ?? true;

  @override
  bool updateShouldNotify(MotionPrefs oldWidget) =>
      animations != oldWidget.animations || haptics != oldWidget.haptics;
}

/// Inserisce [MotionPrefs] leggendo le preferenze salvate.
class MotionPrefsScope extends ConsumerWidget {
  const MotionPrefsScope({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MotionPrefs(
      animations:
          ref.watch(motionAnimationsSettingProvider).valueOrNull ?? true,
      haptics: ref.watch(motionHapticsSettingProvider).valueOrNull ?? true,
      child: child,
    );
  }
}

/// Vibrazioni brevi, solo se l'utente le ha lasciate attive.
abstract final class ForgeHaptics {
  /// Tocco su un pulsante importante (Avvia, Salva…).
  static void tap(BuildContext context) {
    if (MotionPrefs.hapticsOn(context)) HapticFeedback.lightImpact();
  }

  /// Passo completato (serie fatta, secondo del conto alla rovescia).
  static void step(BuildContext context) {
    if (MotionPrefs.hapticsOn(context)) HapticFeedback.mediumImpact();
  }

  /// Traguardo (allenamento finito, digiuno riuscito, step superato).
  static void success(BuildContext context) {
    if (!MotionPrefs.hapticsOn(context)) return;
    HapticFeedback.heavyImpact();
  }
}
