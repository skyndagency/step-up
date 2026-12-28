import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/modeles.dart';
import 'package:stepup_mobile/core/reference.dart';
import 'package:stepup_mobile/core/session.dart';
import 'package:stepup_mobile/design/composants.dart';
import 'package:stepup_mobile/design/theme.dart';
import 'package:stepup_mobile/features/entree/ecran_bienvenue.dart';
import 'package:stepup_mobile/features/entree/ecran_connexion.dart';
import 'package:stepup_mobile/features/entree/ecran_mot_de_passe.dart';
import 'package:stepup_mobile/features/entree/ecran_web_seulement.dart';
import 'package:stepup_mobile/features/inscription/ecran_completer.dart';
import 'package:stepup_mobile/features/inscription/ecran_inscription.dart';

/// Faux serveur : une réponse (code, corps) par chemin.
class Faux implements HttpClientAdapter {
  final reponses = <String, (int, Object?)>{};
  final requetes = <RequestOptions>[];
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? _) async {
    if (o.path != '/auth/config/') requetes.add(o); // réglages publics, lus par le bouton Google
    final (code, d) = reponses[o.path] ?? (404, {'detail': 'absent'});
    return ResponseBody.fromString(jsonEncode(d), code, headers: {'content-type': ['application/json']});
  }
}

final reference = Reference(
  [Choix('CD', 'République démocratique du Congo'), Choix('FR', 'France')],
  {'CD': ['Kinshasa', 'Goma'], 'FR': ['Paris']},
  [Choix('bac3', 'Graduat / Licence / Bachelor (Bac+3)')],
  [Choix('Sciences économiques', 'Sciences économiques')],
  [Choix('Université de Kinshasa', 'Université de Kinshasa', detail: 'UNIKIN · Kinshasa, Lemba')],
);

const refuse = Utilisateur(id: 1, email: 'g@exemple.cd', prenom: 'Grâce', nom: 'Mbuyi', role: 'etudiant', telephone: '+243 820 111 222', pays: 'CD', ville: 'Goma', universite: 'Université de Kinshasa', niveau: 'bac3', filiere: 'Droit', vacation: 'soir', inscription: 'refusee', inscriptionNote: 'Le nom ne correspond pas.');

void main() {
  late Faux s;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final (f, l) in [('InterTight', ['300Light', '400Regular', '500Medium']), ('RobotoMono', ['400Regular'])]) {
      final c = FontLoader(f);
      for (final x in l) {
        c.addFont(Future.value(ByteData.sublistView(File('assets/fonts/${f}_$x.ttf').readAsBytesSync())));
      }
      await c.load();
    }
  });
  setUp(() {
    s = Faux();
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> ouvrir(WidgetTester t, String lieu, {Utilisateur? moi, Size taille = const Size(400, 900), double texte = 1}) async {
    t.view
      ..physicalSize = taille
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final routeur = GoRouter(initialLocation: lieu, routes: [
      GoRoute(path: R.bienvenue, builder: (_, _) => const EcranBienvenue()),
      GoRoute(path: R.connexion, builder: (_, _) => const EcranConnexion()),
      GoRoute(path: R.motDePasse, builder: (_, _) => const EcranMotDePasse()),
      GoRoute(path: R.inscription, builder: (_, _) => const EcranInscription()),
      GoRoute(path: R.completer, builder: (_, _) => const EcranCompleter()),
      GoRoute(path: R.corriger, builder: (_, _) => const EcranCompleter(correction: true)),
      GoRoute(path: R.web, builder: (_, _) => const EcranWebSeulement()),
      GoRoute(path: R.accueil, builder: (_, _) => const Scaffold(body: Text('ACCUEIL'))),
    ]);
    addTearDown(routeur.dispose);
    await t.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        apiProvider.overrideWithValue(Api(base: 'https://exemple.test/api', coffre: CoffreMemoire(), adaptateur: s)),
        referenceProvider.overrideWith((_) => reference),
        if (moi != null) moiProvider.overrideWithValue(moi),
      ],
      child: MaterialApp.router(
        theme: theme(Brightness.light),
        routerConfig: routeur,
        builder: (c, e) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(texte)), child: e!),
      ),
    ));
    await t.pumpAndSettle();
  }

  Finder champ(String l) => find.descendant(of: find.byWidgetPredicate((w) => w is Champ && w.libelle == l), matching: find.byType(TextField));
  Future<void> ecrire(WidgetTester t, String l, String v) => t.enterText(champ(l), v);
  Future<void> appuyer(WidgetTester t, String l) async {
    final b = find.byWidgetPredicate((w) => w is Bouton && w.libelle == l || w is Lien && w.libelle == l);
    await t.ensureVisible(b);
    await t.tap(b);
    await t.pumpAndSettle();
  }

  Future<void> choisir(WidgetTester t, String liste, String v, {bool libre = false}) async {
    final f = find.byWidgetPredicate((w) => w is ChampListe && w.libelle == liste);
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: f, matching: find.byType(InkWell)));
    await t.pumpAndSettle();
    if (libre) {
      await t.enterText(find.descendant(of: find.byType(EcranListe), matching: find.byType(TextField)), v);
      await t.pumpAndSettle();
    }
    await t.tap(find.descendant(of: find.byType(ListView), matching: find.text(libre ? 'Utiliser « $v »' : v)).last);
    await t.pumpAndSettle();
  }

  Future<void> cocher(WidgetTester t) async {
    await t.ensureVisible(find.byType(Coche));
    await t.tap(find.byType(Checkbox));
    await t.pumpAndSettle();
  }

  Future<void> jusquauMotDePasse(WidgetTester t) async {
    await ecrire(t, 'Nom', ' Mbuyi ');
    await ecrire(t, 'Prénom', 'Grâce');
    await appuyer(t, 'Continuer');
    await ecrire(t, 'E-mail', 'grace@exemple.cd');
    await ecrire(t, 'Téléphone', '0820111222');
    await choisir(t, 'Ville', 'Kinshasa');
    await appuyer(t, 'Continuer');
    await choisir(t, 'Université ou institut', 'Institut du Lac', libre: true);
    await choisir(t, 'Niveau', 'Graduat / Licence / Bachelor (Bac+3)');
    await choisir(t, 'Filière', 'Sciences économiques');
    await t.ensureVisible(find.text('Soir'));
    await t.tap(find.text('Soir'));
    await appuyer(t, 'Continuer');
  }

  Future<void> motDePasse(WidgetTester t) async {
    await ecrire(t, 'Mot de passe', 'essai-2026');
    await ecrire(t, 'Confirmer le mot de passe', 'essai-2026');
    await cocher(t);
  }

  testWidgets('chaque étape contrôle ses champs, et rien n’est perdu en revenant', (t) async {
    await ouvrir(t, R.inscription);
    await appuyer(t, 'Continuer');
    expect(find.text('Indiquez votre nom.'), findsOneWidget);
    expect(find.text('Indiquez votre prénom.'), findsOneWidget);
    await ecrire(t, 'Nom', 'Mbuyi');
    await t.pump();
    expect(find.text('Indiquez votre nom.'), findsNothing);
    await ecrire(t, 'Prénom', 'Grâce');
    await appuyer(t, 'Continuer');
    expect(find.text('Étape 2 sur 4 · Contact'), findsOneWidget);
    await ecrire(t, 'E-mail', 'grace@');
    await ecrire(t, 'Téléphone', '820 11');
    await appuyer(t, 'Continuer');
    expect(find.text('Adresse e-mail invalide.'), findsOneWidget);
    expect(find.text('Numéro incomplet : 9 chiffres après +243.'), findsOneWidget);
    // Retour du système : étape d'avant, saisie gardée.
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Étape 1 sur 4 · Identité'), findsOneWidget);
    expect(find.text('Mbuyi'), findsOneWidget);
    await appuyer(t, 'Continuer');
    expect(find.text('grace@'), findsOneWidget);
    await ecrire(t, 'E-mail', 'grace@exemple.cd');
    await ecrire(t, 'Téléphone', '');
    await choisir(t, 'Ville', 'Goma');
    await appuyer(t, 'Continuer');
    await appuyer(t, 'Continuer');
    for (final m in ['Choisissez votre université.', 'Choisissez votre niveau.', 'Indiquez votre filière.', 'Choisissez votre vacation : jour ou soir.']) {
      expect(find.text(m), findsOneWidget);
    }
    expect(s.requetes, isEmpty);
  });

  testWidgets('autre pays : numéro au format international, ville à choisir de nouveau', (t) async {
    await ouvrir(t, R.inscription);
    await ecrire(t, 'Nom', 'Mbuyi');
    await ecrire(t, 'Prénom', 'Grâce');
    await appuyer(t, 'Continuer');
    await ecrire(t, 'E-mail', 'grace@exemple.cd');
    await choisir(t, 'Ville', 'Goma');
    await choisir(t, 'Pays', 'France');
    expect(find.text('Goma'), findsNothing);
    await ecrire(t, 'Téléphone', '0612345678');
    await appuyer(t, 'Continuer');
    expect(find.textContaining('Écrivez le numéro avec l’indicatif'), findsOneWidget);
    expect(find.text('Indiquez une ville.'), findsOneWidget);
    await ecrire(t, 'Téléphone', '+33 6 12 34 56 78');
    await choisir(t, 'Ville', 'Paris');
    await appuyer(t, 'Continuer');
    expect(find.text('Étape 3 sur 4 · Études'), findsOneWidget);
  });

  testWidgets('inscription : corps envoyé exact', (t) async {
    s.reponses['/auth/register/'] = (201, {'access': 'a', 'user': {'id': 1, 'role': 'etudiant'}});
    await ouvrir(t, R.inscription);
    await jusquauMotDePasse(t);
    await ecrire(t, 'Mot de passe', 'court');
    await appuyer(t, 'Créer mon compte');
    expect(find.text('Mot de passe : 8 caractères minimum, avec une lettre et un chiffre.'), findsOneWidget);
    expect(find.text('Les mots de passe ne correspondent pas.'), findsOneWidget);
    expect(find.text('Acceptez les conditions d’utilisation.'), findsOneWidget);
    expect(s.requetes, isEmpty);
    await motDePasse(t);
    await appuyer(t, 'Créer mon compte');
    expect(s.requetes.single.data, {
      'first_name': 'Grâce', 'last_name': 'Mbuyi', 'postnom': '', 'email': 'grace@exemple.cd', 'telephone': '+243820111222', 'pays': 'CD', 'ville': 'Kinshasa',
      'universite': 'Institut du Lac', 'niveau': 'bac3', 'filiere': 'Sciences économiques', 'vacation': 'soir', 'password': 'essai-2026', 'password_confirm': 'essai-2026', 'role': 'etudiant', 'remember': true,
    });
  });

  testWidgets('e-mail déjà pris : retour à l’étape 2 avec le message sous le champ', (t) async {
    const m = 'Un compte existe déjà avec cette adresse e-mail.';
    s.reponses['/auth/register/'] = (400, {'email': [m]});
    await ouvrir(t, R.inscription);
    await jusquauMotDePasse(t);
    await motDePasse(t);
    await appuyer(t, 'Créer mon compte');
    expect(find.text('Étape 2 sur 4 · Contact'), findsOneWidget);
    expect(find.descendant(of: find.byWidgetPredicate((w) => w is Champ && w.libelle == 'E-mail'), matching: find.text(m)), findsOneWidget);
    expect(find.byType(Alerte), findsNothing);
  });

  testWidgets('connexion refusée : message du serveur affiché', (t) async {
    s.reponses['/auth/login/'] = (401, {'detail': 'E-mail ou mot de passe incorrect.'});
    await ouvrir(t, R.connexion);
    await appuyer(t, 'Se connecter');
    expect(find.text('Saisissez votre e-mail et votre mot de passe.'), findsOneWidget);
    await ecrire(t, 'E-mail', 'grace@exemple.cd');
    await ecrire(t, 'Mot de passe', 'faux');
    await appuyer(t, 'Se connecter');
    expect(find.widgetWithText(Alerte, 'E-mail ou mot de passe incorrect.'), findsOneWidget);
    expect(s.requetes.single.data, {'email': 'grace@exemple.cd', 'password': 'faux', 'remember': true});
  });

  testWidgets('fin d’inscription Google : conditions exigées et envoyées', (t) async {
    s.reponses['/auth/complete-profile/'] = (200, {'user': {'id': 1, 'role': 'etudiant'}});
    await ouvrir(t, R.completer, moi: refuse.copyWith(inscription: 'attente', profilComplet: false));
    await appuyer(t, 'Terminer mon inscription');
    expect(find.text('Acceptez les conditions d’utilisation.'), findsOneWidget);
    await cocher(t);
    await appuyer(t, 'Terminer mon inscription');
    final d = s.requetes.single.data as Map;
    expect(d['accept_terms'], isTrue);
    expect(d['vacation'], 'soir');
    expect(d.keys, isNot(contains('email')));
  });

  testWidgets('correction : prérempli, motif affiché, vacation absente, puis accueil', (t) async {
    s.reponses['/auth/me/'] = (200, {'id': 1});
    s.reponses['/auth/inscription/reexamen/'] = (200, {'user': {'id': 1, 'role': 'etudiant'}});
    await ouvrir(t, R.corriger, moi: refuse);
    expect(find.textContaining('Le nom ne correspond pas.'), findsOneWidget);
    expect(find.text('820 111 222'), findsOneWidget);
    expect(find.text('Vacation'), findsNothing);
    await ecrire(t, 'Nom', 'Kalala');
    await appuyer(t, 'Demander un nouvel examen');
    expect(s.requetes.map((r) => '${r.method} ${r.path}'), ['PATCH /auth/me/', 'POST /auth/inscription/reexamen/']);
    final d = s.requetes.first.data as Map;
    expect((d['last_name'], d['telephone'], d.containsKey('vacation')), ('Kalala', '+243820111222', false));
    expect(find.text('ACCUEIL'), findsOneWidget);
  });

  testWidgets('bienvenue : changement de langue, connexion et retour', (t) async {
    await ouvrir(t, R.bienvenue);
    await t.tap(find.text('Français'));
    await t.pumpAndSettle();
    expect(find.text('العربية'), findsOneWidget);
    await t.tap(find.widgetWithText(Rangee, 'Français'));
    await t.pumpAndSettle();
    await appuyer(t, 'Se connecter');
    await appuyer(t, 'Mot de passe oublié ?');
    await appuyer(t, 'Envoyer le lien');
    expect(find.text('Saisissez une adresse e-mail valide.'), findsOneWidget);
    expect(s.requetes, isEmpty);
    await t.enterText(find.byType(TextField), ' moi@exemple.cd ');
    s.reponses['/auth/password/forgot/'] = (409, {'detail': 'La réinitialisation par e-mail n’est pas encore disponible. Contactez la Coordination STEP-Up pour retrouver l’accès à votre compte.'});
    await appuyer(t, 'Envoyer le lien');
    expect(find.textContaining('Contactez la Coordination'), findsOneWidget);
    s.reponses['/auth/password/forgot/'] = (200, {'detail': 'ok'});
    await appuyer(t, 'Envoyer le lien');
    expect(find.textContaining('un lien vient d’être envoyé'), findsOneWidget);
    expect(s.requetes.last.data, {'email': 'moi@exemple.cd'});
    await appuyer(t, 'Retour à la connexion');
    expect(find.text('Rester connecté'), findsOneWidget);
  });

  for (final (nom, taille) in [('360×640', const Size(360, 640)), ('paysage 640×360', const Size(640, 360))]) {
    testWidgets('$nom, texte à 1,3 : aucun débordement', (t) async {
      for (final lieu in [R.bienvenue, R.connexion, R.motDePasse]) {
        await ouvrir(t, lieu, taille: taille, texte: 1.3);
      }
      await ouvrir(t, R.web, moi: refuse.copyWith(role: 'coordination'), taille: taille, texte: 1.3);
      for (final lieu in [R.completer, R.corriger]) {
        await ouvrir(t, lieu, moi: refuse, taille: taille, texte: 1.3);
      }
      await ouvrir(t, R.inscription, taille: taille, texte: 1.3);
      await appuyer(t, 'Continuer');
      await jusquauMotDePasse(t);
      await appuyer(t, 'Créer mon compte');
      expect(find.text('Étape 4 sur 4 · Mot de passe'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
