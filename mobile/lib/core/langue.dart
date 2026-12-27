import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const langues = {'fr': 'Français', 'en': 'English', 'ar': 'العربية', 'zh': '中文'};

Map<String, String> _dico = const {};
String _langue = 'fr';

/// Traduit un texte d'interface. La clé est le texte français, comme sur le site.
/// Toujours écrire la clé en une seule chaîne littérale : `outils/ressources.mjs` la lit dans le code.
/// Valeurs variables : `tr('Étape {n} sur {t}', {'n': 1, 't': 4})`. Ne jamais traduire une donnée saisie (nom, université…).
String tr(String fr, [Map<String, Object?> v = const {}]) {
  var s = _dico[fr] ?? fr;
  v.forEach((k, x) => s = s.replaceAll('{$k}', '$x'));
  return s;
}

String get langueActuelle => _langue;

class LangueNotifier extends Notifier<String> {
  @override
  String build() => _langue;

  Future<void> choisir(String code) async {
    await charger(code);
    state = code;
    (await SharedPreferences.getInstance()).setString('langue', code);
  }

  static Future<void> charger(String code) async {
    final c = langues.containsKey(code) ? code : 'fr';
    _dico = c == 'fr' ? const {} : (jsonDecode(await rootBundle.loadString('assets/i18n/$c.json')) as Map).cast<String, String>();
    _langue = c;
  }

  /// Au démarrage : langue choisie, sinon français (langue de travail de STEP-Up).
  static Future<void> demarrer() async => charger((await SharedPreferences.getInstance()).getString('langue') ?? 'fr');
}

final langueProvider = NotifierProvider<LangueNotifier, String>(LangueNotifier.new);

extension Sens on BuildContext {
  bool get rtl => Directionality.of(this) == TextDirection.rtl;
}
