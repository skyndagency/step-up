import 'package:flutter/widgets.dart';
import 'package:screen_brightness/screen_brightness.dart';

/// Luminosité au maximum tant que l'écran (carte, billet) est affiché au premier plan.
mixin PleineLumiere<T extends StatefulWidget> on State<T> {
  late final AppLifecycleListener _vie;

  /// Vrai quand le réglage a réussi.
  bool claire = false;

  @override
  void initState() {
    super.initState();
    _vie = AppLifecycleListener(onResume: _eclairer, onInactive: _retablir);
    _eclairer();
  }

  @override
  void dispose() {
    _vie.dispose();
    _retablir();
    super.dispose();
  }

  Future<void> _eclairer() async {
    try {
      await ScreenBrightness.instance.setApplicationScreenBrightness(1);
      if (mounted) setState(() => claire = true);
    } on Exception {
      // Réglage indisponible sur cet appareil : le code reste lisible.
    }
  }

  Future<void> _retablir() async {
    try {
      await ScreenBrightness.instance.resetApplicationScreenBrightness();
    } on Exception {
      // Le téléphone reprend son réglage en quittant l'application.
    }
  }
}
