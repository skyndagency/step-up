import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

ThemeMode _mode = ThemeMode.dark;

/// Apparence choisie sur ce téléphone : sombre (par défaut), claire, ou celle du téléphone.
class ApparenceNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => _mode;

  Future<void> choisir(ThemeMode m) async {
    state = _mode = m;
    await (await SharedPreferences.getInstance()).setString('apparence', m.name);
  }

  static Future<void> demarrer() async => _mode = ThemeMode.values.asNameMap()[(await SharedPreferences.getInstance()).getString('apparence')] ?? ThemeMode.dark;
}

final apparenceProvider = NotifierProvider<ApparenceNotifier, ThemeMode>(ApparenceNotifier.new);
