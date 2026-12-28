import 'dart:async';

import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/session.dart';
import 'package:stepup_mobile/features/carte/carte_face.dart';
import 'package:stepup_mobile/features/entree/ecran_bienvenue.dart';
import 'package:stepup_mobile/main.dart';

/// Réponses de `/auth/me/` retenues jusqu'au signal.
class ApiLente extends Api {
  ApiLente() : super(base: 'https://exemple.test/api', coffre: CoffreMemoire());
  final signal = Completer<void>();
  @override
  Future<Json?> reprendre() async => {'id': 1, 'role': 'etudiant'};
  @override
  Future<dynamic> get(String chemin, {Map<String, dynamic>? q}) async {
    await signal.future;
    return {'id': 1, 'role': 'etudiant'};
  }

  @override
  Future<void> fermer() async {}
}

class ApiAccueil extends ApiLente {
  /// Le serveur répond après l'arrivée sur l'écran de bienvenue.
  @override
  Future<void> fermer() => Future.delayed(const Duration(milliseconds: 600));
  @override
  Future<Json?> reprendre() async => {'id': 1, 'role': 'etudiant', 'prenom': 'Grace', 'nom': 'Mbuyi', 'email': 'g@exemple.test', 'inscription': 'attente', 'profil_complet': true, 'conditions_acceptees': true};
  @override
  Future<dynamic> get(String chemin, {Map<String, dynamic>? q}) async => chemin.contains('carte') ? {'card': null, 'step': 'matricule', 'message': ''} : <String, dynamic>{'results': [], 'unread': 0};
}

void main() {
  test('une réponse arrivée après la déconnexion ne rouvre pas la session', () async {
    final api = ApiLente(), c = ProviderContainer(overrides: [apiProvider.overrideWithValue(api)]);
    addTearDown(c.dispose);
    expect((await c.read(sessionProvider.future))?.id, 1);
    final n = c.read(sessionProvider.notifier), relecture = n.actualiser();
    await n.deconnecter();
    api.signal.complete();
    await relecture;
    expect(c.read(sessionProvider).value, isNull);
  });

  test('photo de la carte : seulement l’adresse signée du serveur', () {
    expect(photoCarte('/api/cv/photo/?t=abc').toString(), contains('https://stepup.oyobiso.org/api/cv/photo/?t=abc'));
    for (final p in [null, '', 'https://ailleurs.test/x.png', '//ailleurs.test/api/cv/photo/?t=x', '/api/autre/']) {
      expect(photoCarte(p), isNull, reason: '$p');
    }
  });

  testWidgets('se déconnecter depuis « Mon compte » mène à l’écran de bienvenue', (t) async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting();
    t.view.physicalSize = const Size(360, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(overrides: [apiProvider.overrideWithValue(ApiAccueil())], child: const AppStepUp()));
    Future<void> attendre() async {
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await attendre();
    await t.tap(find.bySemanticsLabel(RegExp('Mon compte')).first);
    await attendre();
    await t.ensureVisible(find.text('Se déconnecter'));
    await attendre();
    await t.tap(find.text('Se déconnecter'));
    await attendre();
    await t.ensureVisible(find.text('Oui, me déconnecter'));
    await attendre();
    await t.tap(find.text('Oui, me déconnecter'));
    await attendre();
    expect(find.byType(EcranBienvenue), findsOneWidget);
    expect(find.text('Créer un compte'), findsOneWidget);
  });
}
