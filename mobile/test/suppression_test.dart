import 'package:flutter/widgets.dart' show EditableText, Size;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/session.dart';
import 'package:stepup_mobile/features/entree/ecran_bienvenue.dart';
import 'package:stepup_mobile/features/parcours/ecran_suppression.dart';
import 'package:stepup_mobile/main.dart';

class _Api extends Api {
  _Api(this.role, this.google) : super(base: 'https://exemple.test/api', coffre: CoffreMemoire());
  final String role;
  final bool google;
  final envois = <Object?>[];
  bool fermee = false;
  @override
  Future<Json?> reprendre() async => {'id': 1, 'role': role, 'prenom': 'Grace', 'nom': 'Mbuyi', 'email': 'g@exemple.test', 'inscription': 'validee', 'profile_completed': !google, 'has_password': !google, 'conditions_acceptees': true};
  @override
  Future<dynamic> get(String chemin, {Map<String, dynamic>? q}) async => chemin.contains('carte') ? {'card': null, 'step': 'matricule', 'message': ''} : <String, dynamic>{'results': [], 'unread': 0};
  @override
  Future<dynamic> post(String chemin, [Object? corps]) async {
    if (chemin != '/auth/account/delete/') return <String, dynamic>{};
    envois.add(corps);
    if (google) return corps.toString() == '{confirm: g@exemple.test}' ? {'deleted': true} : throw const ErreurApi('x', code: 400);
    if ((corps as Map)['password'] != 'bon') throw const ErreurApi('Mot de passe incorrect.', code: 400, champs: {'password': 'Mot de passe incorrect.'});
    return role == 'etudiant' ? {'deleted': true} : {'deleted': false, 'detail': 'Votre demande est transmise à l’administration de STEP-Up.'};
  }

  @override
  Future<void> fermer() async => fermee = true;
}

void main() {
  Future<void> attendre(WidgetTester t) async {
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<_Api> ouvrir(WidgetTester t, String role, {bool google = false}) async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting();
    t.view.physicalSize = const Size(360, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final api = _Api(role, google);
    await t.pumpWidget(ProviderScope(overrides: [apiProvider.overrideWithValue(api)], child: const AppStepUp()));
    await attendre(t);
    if (role == 'etudiant' && !google) {
      await t.tap(find.bySemanticsLabel(RegExp('Mon compte')).first);
      await attendre(t);
    }
    await t.ensureVisible(find.text('Supprimer mon compte'));
    await attendre(t);
    await t.tap(find.text('Supprimer mon compte'));
    await attendre(t);
    expect(find.byType(EcranSuppression), findsOneWidget);
    return api;
  }

  Future<void> envoyer(WidgetTester t, String mdp, String bouton) async {
    if (mdp.isNotEmpty) await t.enterText(find.byType(EditableText), mdp);
    await t.ensureVisible(find.text(bouton));
    await attendre(t);
    await t.tap(find.text(bouton));
    await attendre(t);
  }

  testWidgets('étudiant : mot de passe exigé, puis compte supprimé et retour à l’accueil', (t) async {
    final api = await ouvrir(t, 'etudiant');
    const oui = 'Oui, supprimer définitivement';
    await envoyer(t, '', oui);
    expect(api.envois, isEmpty);
    await envoyer(t, 'mauvais', oui);
    expect(find.text('Mot de passe incorrect.'), findsOneWidget);
    expect(api.fermee, isFalse);
    await envoyer(t, 'bon', oui);
    expect(api.fermee, isTrue);
    expect(find.byType(EcranSuppression), findsNothing);
    expect(find.byType(EcranBienvenue), findsOneWidget);
  });

  testWidgets('compte Google au profil incomplet : l’adresse e-mail confirme', (t) async {
    final api = await ouvrir(t, 'etudiant', google: true);
    await envoyer(t, 'g@exemple.test', 'Oui, supprimer définitivement');
    expect(api.fermee, isTrue);
    expect(find.byType(EcranBienvenue), findsOneWidget);
  });

  testWidgets('entreprise : simple demande, le compte reste ouvert', (t) async {
    final api = await ouvrir(t, 'entreprise');
    await envoyer(t, 'bon', 'Envoyer la demande');
    expect(find.textContaining('Votre demande est transmise'), findsOneWidget);
    expect(api.fermee, isFalse);
  });
}
