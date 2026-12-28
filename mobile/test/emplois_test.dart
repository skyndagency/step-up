import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/reference.dart';
import 'package:stepup_mobile/core/session.dart';
import 'package:stepup_mobile/core/telephone.dart';
import 'package:stepup_mobile/design/composants.dart';
import 'package:stepup_mobile/design/theme.dart';
import 'package:stepup_mobile/features/agenda/ecran_agenda.dart';
import 'package:stepup_mobile/features/agenda/rendez_vous.dart';
import 'package:stepup_mobile/features/emplois/ecran_emplois.dart';
import 'package:stepup_mobile/features/emplois/emplois.dart';
import 'package:stepup_mobile/features/stage/ecran_stage.dart';
import 'package:stepup_mobile/features/stage/lettre.dart';
import 'package:stepup_mobile/features/stage/stage.dart';

String dans(int jours) => DateTime.now().add(Duration(days: jours)).toIso8601String().substring(0, 10);

Json offre(int n, {String contrat = 'STAGE_PRO', String titre = 'Assistant comptable', int entreprise = 40, String statut = 'publiee', int limite = 20}) => {
      'id': 'so-$n', 'srv': n, 'ref': 'EMP-027-000$n', '_entreprise': {'srv': entreprise, 'name': entreprise == 40 ? 'Société Minière du Haut-Katanga Oriental' : 'Rawbank'}, 'titre': titre, 'contrat': contrat,
      'desc': 'Tenue des comptes et classement des pièces.', 'profil': 'Rigueur.', 'niveau_min': 'bac3', 'filieres': ['Économie'], 'pays': 'CD', 'ville': 'Kinshasa', 'limite': dans(limite), 'salaire': '', 'statut': statut,
    };
Json candidature(int n, int o, {String coord = 'a_examiner', String? ent, String motif = '', bool retiree = false, Json? entretien, String? rdv, String code = '', String? lettre}) => {
      'id': 'sa-$n', 'srv': n, 'ref': 'CAN-027-000$n', 'offer_id': 'so-$o', '_entreprise': {'srv': 40, 'name': 'Société Minière'}, 'letter': lettre ?? 'Madame, Monsieur…', 'submitted_at': '2026-12-2${n}T10:00:00Z', 'withdrawn': retiree, 'stage_code_text': code,
      'coord': {'status': coord, 'motif': motif}, 'ent': {'status': ent, 'interview': entretien, 'appointment_id': rdv}, 'history': [{'at': '2026-12-20T10:00:00Z', 'actor': 'Grâce Mbuyi', 'action': 'Candidature envoyée', 'detail': ''}],
    };
Json rdv(int n, int a, {int jours = 5, String statut = 'confirme', bool visio = false, String motif = ''}) => {
      'id': 'sr-$n', 'srv': n, 'kind': 'entretien', 'application_id': 'sa-$a', 'offer_id': 'so-1', 'entreprise': 'Société Minière', 'date': dans(jours), 'start': '10:00', 'end': '10:45', 'mode': visio ? 'visio' : 'site',
      'lieu': visio ? {'lien': 'https://meet.exemple.test/abc'} : {'adresse': '12, avenue du Commerce, Gombe', 'salle': 'Salle B', 'contact': 'Aline Mukendi', 'contact_tel': '+243820111222'}, 'note': 'Apportez une pièce d’identité.', 'status': statut, 'cancel_motif': motif, 'offer': 'Assistant comptable', 'ref': 'CAN-027-0001',
    };
Json code({String statut = 'active', List<int> entreprises = const [40, 41], List<Json> uses = const [], int expire = 90}) => {
      'id': 'sc-1', 'srv': 1, 'code': 'SA-UNIKIN-27ABCDEF-7', 'status': statut, 'created_at': '2026-12-20T10:00:00Z', 'expires_at': dans(expire), 'max_uses': 2, 'uses': uses, 'university': {'name': 'Université de Kinshasa', 'sigle': 'UNIKIN'},
      'student': {'prenom': 'Grâce', 'nom': 'Mbuyi', 'filiere': 'Économie', 'suId': null}, 'revoke_motif': statut == 'revoked' ? 'Inscription annulée' : '', 'company_motifs': {'srv-u41': 'Plus de place'},
      'companies': [for (final e in entreprises) {'id': 'srv-u$e', 'srv': e, 'name': e == 40 ? 'Société Minière' : 'Rawbank', 'ville': 'Kinshasa', 'adresse': '', 'response': e == 41 ? 'declinee' : 'en_attente'}],
      'letter': {'ref': 'LSA/UNIKIN/027/0001', 'debut': dans(10), 'fin': dans(expire), 'duree': '2 mois', 'promotion': 'L3', 'faculte': 'Économie', 'encadreur': 'Prof. Kabasele', 'objet': '', 'signataire': 'Département des stages'},
    };
Json stage({String univ = 'validee'}) => {
      'id': 'st-1', 'ref': 'STG-027-0001', 'intitule': 'Comptabilité générale', 'entreprise': {'name': 'Société Minière'}, 'debut': dans(-60), 'fin': dans(-2), 'maitre': {'nom': 'Aline Mukendi'},
      'cotation': {'status': 'transmitted_locked', 'total': 16.5, 'mention': 'Grande distinction', 'scores': {'savoir_etre': 7, 'competences': 6.5, 'initiative': 3.0}, 'recommandation': 'embauche', 'appreciations': {'points_forts': 'Ponctualité', 'axes': '', 'commentaire': 'Très bon stage.'}, 'univ': {'status': univ}},
    };

class Serveur implements HttpClientAdapter {
  List<Json> offres = [offre(1), offre(2, contrat: 'STAGE_ACA', titre: 'Stage en gestion'), offre(3, contrat: 'CDI', titre: 'Caissier', entreprise: 41)], candidatures = [], rdvs = [], codes = [], demandes = [], stages = [];
  Json contexte = {'university': {'name': 'Université de Kinshasa'}, 'filiere': 'Économie', 'niveau': 'bac3', 'can_request': true, 'block': ''};
  String carte = 'paiement';
  bool panne = false, perdre = false;
  String? refus;
  Json? dossier;
  final journal = <String>[];
  Json? recu;
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? _) async {
    journal.add('${o.method} ${o.path}');
    ResponseBody rep(Object? d, [int code = 200]) => ResponseBody.fromString(jsonEncode(d), code, headers: {'content-type': ['application/json']});
    if (o.path == '/auth/refresh/') return rep({'access': 'a', 'user': {'id': 1, 'role': 'etudiant', 'first_name': 'Grâce', 'last_name': 'Mbuyi', 'niveau': 'bac2', 'inscription': 'validee', 'matricule': 'ETU-26-3635634-X'}});
    if (panne) throw DioException.connectionError(requestOptions: o, reason: 'coupure');
    if (o.method == 'POST') {
      recu = jsonDecode(jsonEncode(o.data)) as Json;
      if (refus != null) return rep({'detail': refus}, 400);
      if (o.path == '/jobs/candidatures/') {
        final aca = recu!['code'] != '';
        candidatures = [candidature(9, int.parse('${recu!['offer']}'.substring(3)), coord: aca ? 'validee' : 'a_examiner', ent: aca ? 'nouvelle' : null, lettre: '${recu!['letter']}')];
      } else if (o.path.startsWith('/jobs/candidatures/')) {
        candidatures = [candidature(1, 1, retiree: recu!['action'] == 'withdraw', lettre: recu!['letter'] as String?)];
      } else {
        contexte = {...contexte, 'can_request': false, 'block': 'Une demande est déjà en attente de validation.'};
        demandes = [demande('pending_department')];
      }
      if (perdre) throw DioException.connectionError(requestOptions: o, reason: 'coupure');
      return rep({'ok': true});
    }
    return switch (o.path) {
      '/jobs/sync/' => rep({'offers': offres, 'applications': candidatures, 'appointments': rdvs}),
      '/stages/sync/' => rep({'codes': codes, 'requests': demandes, 'internships': stages, 'context': contexte, 'available': [for (final (i, n) in ['Société Minière', 'Rawbank', 'Bralima'].indexed) {'id': 'srv-u${40 + i}', 'srv': 40 + i, 'name': n, 'ville': 'Kinshasa', 'capacity': 3, 'fields': ['Économie']}]}),
      '/cohorte/carte/' => rep({'step': carte, 'card': null, 'message': ''}),
      '/cohorte/sync/' => rep({'mine': dossier, 'open': null}),
      '/cv/me/' => rep({'cv': {'updated_at': '2026-12-20T10:00:00Z', 'personal': {'title': 'Économiste'}}}),
      _ => rep({}),
    };
  }
}

Json demande(String statut, {String motif = ''}) => {'id': 'rq-1', 'srv': 1, 'status': statut, 'created_at': '2026-12-20T10:00:00Z', 'academic_year': '2026-2027', 'desired_period': {'debut': dans(20), 'fin': dans(80)}, 'rejection_reason': motif, 'university': {'name': 'Université de Kinshasa'}, 'company_1': {'name': 'Société Minière', 'ville': 'Kinshasa'}, 'company_2': {'name': 'Rawbank', 'ville': 'Kinshasa'}};

late Reference _listes;
late CoffreMemoire coffre;

Future<void> ouvrir(WidgetTester t, Serveur s, String lieu, {Brightness mode = Brightness.light}) async {
  t.view
    ..physicalSize = const Size(360, 640)
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final routeur = GoRouter(initialLocation: lieu, routes: [
    GoRoute(path: R.accueil, builder: (_, _) => const Text('accueil')),
    GoRoute(path: R.cohorte, builder: (_, _) => const Scaffold(body: Text('dossier cohorte'))),
    GoRoute(path: R.cv, builder: (_, _) => const Scaffold(body: Text('cv'))),
    GoRoute(path: R.emplois, builder: (_, _) => const EcranEmplois()),
    GoRoute(path: R.stage, builder: (_, _) => const EcranStage()),
    GoRoute(path: R.rendezVous, builder: (_, _) => const EcranAgenda()),
  ]);
  final conteneur = ProviderContainer(overrides: [apiProvider.overrideWithValue(Api(base: 'https://exemple.test/api', coffre: coffre, adaptateur: s)), coffreProvider.overrideWithValue(coffre), referenceProvider.overrideWith((_) => _listes)]);
  addTearDown(conteneur.dispose);
  conteneur.listen(sessionProvider, (_, _) {});
  await t.pump(const Duration(milliseconds: 50));
  await t.pumpWidget(UncontrolledProviderScope(
      container: conteneur,
      child: MaterialApp.router(theme: theme(mode), routerConfig: routeur, scaffoldMessengerKey: messager, builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.3), disableAnimations: true), child: w!))));
  await attendre(t);
}

Future<void> attendre(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

/// Fait défiler jusqu'à [f] : une longue liste ne construit que ce qui est proche de l'écran.
Future<void> approcher(WidgetTester t, Finder f) async {
  for (var i = 0; i < 20 && f.evaluate().isEmpty; i++) {
    await t.drag(find.byType(ListView).last, const Offset(0, -300), warnIfMissed: false);
    await attendre(t);
  }
}

Future<void> toucher(WidgetTester t, String x) async {
  await approcher(t, find.text(x));
  final f = find.text(x).last;
  await t.ensureVisible(f);
  await attendre(t);
  await t.tap(f);
  await attendre(t);
}

Finder vu(String x) => find.text(x, skipOffstage: false);
Finder contient(String x) => find.textContaining(x, skipOffstage: false);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await initializeDateFormatting();
    final c = ProviderContainer();
    _listes = await c.read(referenceProvider.future);
    c.dispose();
  });
  setUp(() => coffre = CoffreMemoire('r'));

  group('règles', () {
    test('offres : ouvertes, filtrées, retrouvées', () {
      final e = Emplois({'offers': [offre(1), offre(2, statut: 'cloturee'), offre(3, limite: -1), offre(4, limite: 0, contrat: 'CDI', titre: 'Économètre')]});
      expect(e.offres.map((o) => o.id), ['so-1', 'so-4']);
      expect(e.offre('so-2'), isNotNull);
      expect(filtrerOffres(e.offres, contrat: 'CDI').single.id, 'so-4');
      expect(filtrerOffres(e.offres, mots: 'econometre  KATANGA').single.id, 'so-4');
      expect(filtrerOffres(e.offres, mots: 'zzz'), isEmpty);
    });

    test('suivi d’une candidature', () {
      EtatCandidature s(Json j) => Candidature(j).etat;
      expect(s(candidature(1, 1)).etape, 1);
      expect(s(candidature(1, 1, coord: 'refusee')).echec, isTrue);
      expect(s(candidature(1, 1, coord: 'validee', ent: 'nouvelle')).etape, 2);
      expect(s(candidature(1, 1, coord: 'validee', ent: 'entretien')).etape, 4);
      expect((s(candidature(1, 1, coord: 'validee', ent: 'retenue')).etape, s(candidature(1, 1, coord: 'validee', ent: 'retenue')).echec), (5, false));
      final close = Candidature(candidature(1, 1, coord: 'validee', retiree: true, motif: 'Clôturée automatiquement : …'));
      expect((close.cloturee, close.retirable, close.etat.libelle), (true, false, 'Clôturée (code de stage verrouillé)'));
      expect(Candidature(candidature(1, 1, coord: 'validee', ent: 'retenue')).retirable, isFalse);
      final e = Emplois({'applications': [candidature(1, 1, retiree: true), candidature(2, 2, coord: 'complement')]});
      expect((e.pour('so-1'), e.pour('so-2')?.id, e.aCompleter), (null, 'sa-2', 1));
    });

    test('rendez-vous : le confirmé passe avant l’annulé', () {
      final e = Emplois({'applications': [candidature(1, 1, rdv: 'sr-2')], 'appointments': [rdv(1, 1, statut: 'annule', jours: 9), rdv(2, 1, jours: 3)]});
      expect(e.rendezVousDe(e.candidatures.single)?.id, 'sr-2');
      final r = e.rendezVous.first;
      expect((r.aVenir(r.fin), r.aVenir(r.fin.add(const Duration(days: 1))), e.rendezVous.last.aVenir()), (true, false, false));
      final v = RendezVous({...rdv(3, 1, visio: true), 'date': '2027-01-05'});
      expect(v.debut.toUtc(), DateTime.utc(2027, 1, 5, 9), reason: 'à distance : heure de Kinshasa');
    });

    test('fichier d’agenda', () {
      final f = fichierAgenda(id: 'sr-1', titre: 'Entretien · A, B', debut: DateTime(2027, 1, 5, 9, 30), fin: DateTime(2027, 1, 5, 10), lieu: 'Gombe; 12', note: 'Une\nDeux', cree: DateTime.utc(2026, 12, 27, 8));
      expect(f, contains('DTSTART:20270105T093000\r\nDTEND:20270105T100000'));
      expect(f, contains(r'SUMMARY:Entretien · A\, B'));
      expect(f, contains(r'LOCATION:Gombe\; 12'));
      expect(f, contains(r'DESCRIPTION:Une\nDeux'));
      expect(f, contains('DTSTAMP:20261227T080000Z'));
    });

    test('code de stage joint à une candidature', () {
      final o = Offre(offre(2, contrat: 'STAGE_ACA'));
      CodeStage? c(List<Json> l, [List<Json> a = const []]) => codePour(o, [for (final x in l) CodeStage(x)], [for (final x in a) Candidature(x)]).code;
      expect(c([code()]), isNotNull);
      for (final x in [code(statut: 'validated_and_locked'), code(statut: 'revoked'), code(expire: -1), code(entreprises: [41, 42]), code(uses: [{'entreprise': 41, 'application': 5}, {'entreprise': 42, 'application': 6}])]) {
        expect(c([x]), isNull);
      }
      final servi = code(uses: [{'entreprise': 40, 'application': 1}]);
      expect(c([servi], [candidature(1, 7)]), isNull);
      expect(c([servi], [candidature(1, 7, retiree: true)]), isNotNull, reason: 'candidature retirée : le code peut resservir');
      expect(codePour(o, [CodeStage(code(entreprises: [41]))], const []).raison, contains('Rawbank'));
    });

    test('dates : mois ajoutés, lettre', () {
      expect(plusMois(DateTime(2027, 1, 31), 1), DateTime(2027, 2, 28));
      expect(plusMois(DateTime(2027, 11, 15), 3), DateTime(2028, 2, 15));
      expect((dateLettre('2027-03-01'), dateLettre(null)), ('1er mars 2027', '…'));
    });

    test('cotation : montrée seulement après validation par l’établissement', () {
      expect(Stage(stage()).cotation?['total'], 16.5);
      expect(Stage(stage(univ: 'recue')).cotation, isNull);
      expect(Stage({...stage(), 'cotation': {'status': 'brouillon', 'total': 9, 'univ': null}}).cotation, isNull);
    });

    test('liens : seulement le web et le téléphone', () async {
      expect(await ouvrirDehors(Uri.parse('javascript:alert(1)')), isFalse);
      expect(await ouvrirDehors(Uri.parse('intent://x')), isFalse);
      expect(appel('+243 820 111 222').toString(), 'tel:+243820111222');
    });

    test('lettre en PDF', () async {
      final o = await construireLettre(CodeStage(code()));
      expect(String.fromCharCodes(o.take(5)), '%PDF-');
      expect(await construireLettre(CodeStage({'code': 'SA-X-27ABCDEF-7'})), isNotEmpty);
    });
  });

  group('offres à 360 × 640, texte à 1,3', () {
    testWidgets('liste, filtre, recherche', (t) async {
      await ouvrir(t, Serveur(), R.emplois);
      expect(vu('Offres (3)'), findsOneWidget);
      await t.tap(find.descendant(of: find.byType(Filtres), matching: find.text('CDI')));
      await attendre(t);
      expect((vu('Caissier').evaluate().length, vu('Assistant comptable').evaluate().length), (1, 0));
      await toucher(t, 'Toutes');
      await t.enterText(find.byType(TextField), 'gestion');
      await attendre(t);
      expect(vu('Stage en gestion'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'zzz');
      await attendre(t);
      expect(vu('Aucune offre trouvée'), findsOneWidget);
    });

    testWidgets('postuler : lettre trop courte, accord, envoi, suivi', (t) async {
      final s = Serveur();
      await ouvrir(t, s, R.emplois, mode: Brightness.dark);
      await toucher(t, 'Assistant comptable');
      expect(contient('au-dessus du vôtre'), findsOneWidget);
      await toucher(t, 'Postuler');
      await toucher(t, 'Envoyer ma candidature');
      expect(vu('Votre lettre doit contenir au moins 100 caractères.'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'm' * 120);
      await attendre(t);
      await toucher(t, 'Envoyer ma candidature');
      expect(vu('Cochez l’autorisation de transmission.'), findsOneWidget);
      expect(s.recu, isNull);
      await t.ensureVisible(find.byType(Coche));
      await attendre(t);
      await t.tap(find.byType(Coche));
      await t.pump(const Duration(seconds: 1));
      expect(coffre.secours.values.single, 'm' * 120, reason: 'lettre gardée tant qu’elle n’est pas partie');
      await toucher(t, 'Envoyer ma candidature');
      expect(s.recu, {'offer': 'so-1', 'letter': 'm' * 120, 'code': ''});
      expect(coffre.secours, isEmpty);
      expect(contient('Vous avez postulé'), findsOneWidget);
      await toucher(t, 'Voir ma candidature');
      expect(vu('En vérification par la Coordination'), findsOneWidget);
    });

    testWidgets('lettre reprise après une fermeture, réponse perdue en route', (t) async {
      final s = Serveur()..perdre = true;
      coffre.secours['lettre_1_so-1'] = 'n' * 130;
      await ouvrir(t, s, R.emplois);
      await toucher(t, 'Assistant comptable');
      await toucher(t, 'Postuler');
      expect(find.text('n' * 130), findsOneWidget);
      await t.ensureVisible(find.byType(Coche));
      await attendre(t);
      await t.tap(find.byType(Coche));
      await toucher(t, 'Envoyer ma candidature');
      expect(contient('Vous avez postulé'), findsOneWidget, reason: 'enregistrée malgré la coupure');
    });

    testWidgets('déjà enregistrée à l’essai précédent : le refus « déjà postulé » vaut réussite', (t) async {
      final s = Serveur();
      coffre.secours['lettre_1_so-1'] = 'n' * 130;
      await ouvrir(t, s, R.emplois);
      await toucher(t, 'Assistant comptable');
      await toucher(t, 'Postuler');
      s
        ..refus = 'Vous avez déjà postulé à cette offre.'
        ..candidatures = [candidature(1, 1, lettre: 'n' * 130)];
      await t.ensureVisible(find.byType(Coche));
      await attendre(t);
      await t.tap(find.byType(Coche));
      await toucher(t, 'Envoyer ma candidature');
      expect(contient('Vous avez postulé'), findsOneWidget);
      expect(coffre.secours, isEmpty);
    });

    testWidgets('sans matricule : bloqué, sauf si le dossier est déjà déposé', (t) async {
      final s = Serveur()..carte = 'matricule';
      await ouvrir(t, s, R.emplois);
      await toucher(t, 'Assistant comptable');
      expect(contient('dès que votre matricule'), findsOneWidget);
      await t.tap(find.bySemanticsLabel('Retour').last);
      await attendre(t);
      s.dossier = {'srv': 1, 'status': 'deposee', 'form': <String, dynamic>{}};
      await toucher(t, 'Assistant comptable');
      expect(find.text('Postuler'), findsOneWidget);
    });

    testWidgets('refus du serveur : message, lettre conservée', (t) async {
      final s = Serveur()..refus = 'Vous avez déjà postulé à cette offre.';
      coffre.secours['lettre_1_so-1'] = 'n' * 130;
      await ouvrir(t, s, R.emplois);
      await toucher(t, 'Assistant comptable');
      await toucher(t, 'Postuler');
      await t.ensureVisible(find.byType(Coche));
      await attendre(t);
      await t.tap(find.byType(Coche));
      await toucher(t, 'Envoyer ma candidature');
      expect(find.text('Vous avez déjà postulé à cette offre.'), findsOneWidget);
      expect(coffre.secours, isNotEmpty);
    });

    testWidgets('sans dossier Cohorte : on y est conduit', (t) async {
      await ouvrir(t, Serveur()..carte = 'cohorte', R.emplois);
      await toucher(t, 'Assistant comptable');
      expect(find.text('Postuler'), findsNothing);
      await toucher(t, 'Ouvrir mon dossier');
      expect(find.text('dossier cohorte'), findsOneWidget);
    });

    testWidgets('stage académique : code exigé, puis joint tout seul', (t) async {
      final s = Serveur();
      await ouvrir(t, s, R.emplois);
      await toucher(t, 'Stage en gestion');
      expect(contient('il faut un code d’autorisation'), findsOneWidget);
      s.codes = [code()];
      await toucher(t, 'Ouvrir mon stage académique');
      expect(find.text('Mon stage académique'), findsOneWidget);
      await t.tap(find.bySemanticsLabel('Retour').last);
      await attendre(t);
      await toucher(t, 'Postuler');
      expect(vu('SA-UNIKIN-27ABCDEF-7'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'm' * 100);
      await attendre(t);
      await t.ensureVisible(find.byType(Coche));
      await attendre(t);
      await t.tap(find.byType(Coche));
      await toucher(t, 'Envoyer ma candidature');
      expect(s.recu?['code'], 'SA-UNIKIN-27ABCDEF-7');
    });

    testWidgets('complément demandé, puis retrait', (t) async {
      final s = Serveur()..candidatures = [candidature(1, 1, coord: 'complement', motif: 'Lettre trop générale.')];
      await ouvrir(t, s, R.emplois);
      expect(contient('attend un complément'), findsOneWidget);
      await toucher(t, 'Mes candidatures (1)');
      await toucher(t, 'Assistant comptable');
      expect(contient('Lettre trop générale.'), findsWidgets);
      await toucher(t, 'Compléter et renvoyer');
      await t.enterText(find.byType(TextField), 'k' * 140);
      await toucher(t, 'Renvoyer à la Coordination');
      expect(s.recu, {'action': 'resubmit', 'letter': 'k' * 140});
      expect(find.text('Compléter et renvoyer'), findsNothing);
      await t.pump(const Duration(seconds: 5)); // le message bref se ferme
      await attendre(t);
      await toucher(t, 'Retirer ma candidature');
      await toucher(t, 'Retirer');
      expect(s.recu, {'action': 'withdraw'});
      expect(vu('Retirée'), findsOneWidget);
    });

    testWidgets('panne : « Réessayer », puis contenu gardé', (t) async {
      final s = Serveur()..panne = true;
      await ouvrir(t, s, R.emplois);
      expect(find.text('Contenu indisponible'), findsOneWidget);
      await toucher(t, 'Réessayer');
      expect((find.text('Contenu indisponible').evaluate().length, t.takeException()), (1, null));
      s.panne = false;
      await toucher(t, 'Réessayer');
      expect(vu('Assistant comptable'), findsOneWidget);
      s.panne = true;
      await t.fling(find.byType(ListView), const Offset(0, 400), 1000);
      await attendre(t);
      await attendre(t);
      expect(vu('Assistant comptable'), findsOneWidget);
    });
  });

  testWidgets('rendez-vous : à venir, passés, agenda du téléphone', (t) async {
    final appels = <MethodCall>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('org.oyobiso.stepup/agenda'), (m) async {
      appels.add(m);
      return null;
    });
    final s = Serveur()
      ..candidatures = [candidature(1, 1, coord: 'validee', ent: 'entretien', rdv: 'sr-1')]
      ..rdvs = [rdv(1, 1), rdv(2, 1, jours: -4), rdv(3, 1, statut: 'annule', motif: 'Responsable absent')];
    await ouvrir(t, s, R.rendezVous);
    expect(contient('avenue du Commerce'), findsOneWidget);
    await toucher(t, 'Ajouter à mon agenda');
    final a = appels.single.arguments as Map;
    expect((a['titre'], a['lieu'], (a['fin'] as int) - (a['debut'] as int)), ('Entretien · Société Minière', '12, avenue du Commerce, Gombe · Salle B', 45 * 60000));
    await toucher(t, 'Passés ou annulés');
    expect(contient('Responsable absent'), findsOneWidget);
    await toucher(t, 'Voir la candidature');
    expect(find.text('Ma candidature'), findsOneWidget);
    expect(contient('Aline Mukendi'), findsWidgets);
  });

  group('stage académique à 360 × 640, texte à 1,3', () {
    testWidgets('demande : contrôles, envoi, suivi', (t) async {
      final s = Serveur();
      await ouvrir(t, s, R.stage);
      await toucher(t, 'Demander mon code de stage');
      await toucher(t, 'Soumettre ma demande');
      expect(vu('Choisissez une entreprise.'), findsNWidgets(2));
      for (final (i, n) in [(0, 'Rawbank'), (1, 'Bralima')]) {
        await t.ensureVisible(find.byType(ChampListe).at(i));
        await attendre(t);
        await t.tap(find.descendant(of: find.byType(ChampListe).at(i), matching: find.byType(InkWell)));
        await attendre(t);
        if (i == 1) expect(find.descendant(of: find.byType(EcranListe), matching: find.text('Rawbank')), findsNothing, reason: 'déjà choisie');
        await toucher(t, n);
      }
      await toucher(t, '3 mois');
      await toucher(t, 'Soumettre ma demande');
      await toucher(t, 'Soumettre');
      expect((s.recu?['company_choice_1_id'], s.recu?['company_choice_2_id']), ('srv-u41', 'srv-u42'));
      expect(DateTime.parse('${s.recu?['fin']}'), plusMois(DateTime.parse('${s.recu?['debut']}'), 3));
      expect(vu('Ma demande'), findsOneWidget);
      expect(find.text('Demander mon code de stage'), findsNothing);
    });

    testWidgets('refus, code actif, code révoqué, blocage, cotation', (t) async {
      final s = Serveur()
        ..demandes = [demande('rejected', motif: 'Période incompatible')]
        ..stages = [stage(), {...stage(univ: 'recue'), 'id': 'st-2', 'intitule': 'Audit'}];
      await ouvrir(t, s, R.stage, mode: Brightness.dark);
      expect(contient('Période incompatible'), findsOneWidget);
      await toucher(t, 'Mes stages');
      expect(contient('16.5/20'), findsOneWidget);
      expect(contient('3/4'), findsWidgets);
      expect(contient('dès que votre établissement'), findsOneWidget);
      await toucher(t, 'Demande et code');
      s
        ..codes = [code()]
        ..demandes = [demande('approved')]
        ..contexte = {...s.contexte, 'can_request': false, 'block': 'Vous avez déjà un code d’autorisation actif.'};
      await t.fling(find.byType(ListView), const Offset(0, 400), 1000);
      await attendre(t);
      await attendre(t);
      expect(vu('SA-UNIKIN-27ABCDEF-7'), findsOneWidget);
      expect(contient('Plus de place'), findsOneWidget);
      expect(contient('déjà un code'), findsNothing, reason: 'le code est affiché, inutile de l’annoncer comme un blocage');
      s
        ..codes = [code(statut: 'revoked')]
        ..contexte = {...s.contexte, 'block': 'Le Département des stages de votre établissement n’est pas encore inscrit sur STEP-Up.'};
      await t.fling(find.byType(ListView), const Offset(0, 400), 1000);
      await attendre(t);
      await attendre(t);
      expect(contient('Inscription annulée'), findsOneWidget);
      expect(vu('Voir ma lettre de stage (PDF)'), findsNothing);
      expect(contient('pas encore inscrit'), findsOneWidget);
    });
  });
}
