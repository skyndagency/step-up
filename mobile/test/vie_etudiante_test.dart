import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/reference.dart';
import 'package:stepup_mobile/core/session.dart';
import 'package:stepup_mobile/design/composants.dart';
import 'package:stepup_mobile/design/theme.dart';
import 'package:stepup_mobile/features/scanner/appareil.dart';
import 'package:stepup_mobile/features/campagnes/campagnes.dart';
import 'package:stepup_mobile/features/elections/elections.dart';
import 'package:stepup_mobile/features/messages/messages.dart';
import 'package:stepup_mobile/features/notifications/notifications.dart';

String iso(int jours) => DateTime.now().toUtc().add(Duration(days: jours)).toIso8601String();

Json actualite({bool sondage = false}) => {
      'id': 'sn-7', 'srv': 7, 'title': 'Bourses d’été ouvertes', 'category': sondage ? 'sondage' : 'opportunites', 'category_label': 'Opportunités', 'excerpt': 'Un résumé.', 'body': 'Premier paragraphe.\n\nSecond paragraphe.', 'is_featured': true,
      'cover_file_id': null, 'event': null, 'published_at': iso(-1), 'viewed': false, 'social': {'likes': 2, 'liked': false, 'comments': 0, 'shares': {'total': 0}},
      'poll': sondage ? {'multiple': false, 'closes_at': iso(3), 'closed': false, 'voters': 4, 'voted': [], 'show': false, 'options': [{'id': 1, 'label': 'Le matin'}, {'id': 2, 'label': 'Le soir'}]} : null,
    };
Json activite({bool gratuite = true, Json? billet, int? restantes = 3}) => {
      'code': 'ACT-1', 'title': 'Atelier de rédaction du CV', 'description': 'Apportez votre CV.', 'starts_at': iso(4), 'ends_at': null, 'place': 'Salle 12, Gombe', 'price': '5000.00', 'currency': 'CDF', 'state': 'open', 'capacity': 40, 'remaining': restantes, 'free': gratuite, 'poster': false,
      'photos': [], 'participants': 37, 'kind': 'atelier', 'kind_label': 'Atelier', 'hours': 3.0, 'modules': ['Structure', 'Mots-clés'], 'mine': {'ticket': billet, 'last_payment': null}, 'methods': {}, 'operators': {}, 'test_mode': true,
    };
final billet = {'code': 'KEY-ABCD-1234', 'card': 'ETU-26-3635634-X', 'valid': true, 'scanned_at': null, 'created_at': iso(0), 'activity': {'code': 'ACT-1', 'title': 'Atelier de rédaction du CV', 'starts_at': iso(4), 'place': 'Salle 12'}};
Json election({String phase = 'vote', bool enrole = true, bool vote = false, String? jeton, List<Json> candidatures = const [], List<Json>? resultats}) => {
      'id': 3, 'title': 'Bureau des étudiants 2027', 'description': '', 'scope_label': 'Tous les étudiants STEP-Up', 'phase': phase, 'cand_start': iso(-9), 'cand_end': iso(phase == 'candidatures' ? 2 : -5), 'vote_start': iso(-1), 'vote_end': iso(1), 'enrol_price': '0.00', 'currency': 'CDF', 'free': true, 'pay_code': '',
      'youtube_channel': '', 'open': true, 'enrolled': enrole, 'voted': vote,
      'posts': [
        {'id': 10, 'title': 'Président(e)', 'seats': 1, 'allow_blank': false, 'conditions': 'Être inscrit\nÊtre en L2', 'candidates': [for (final (i, n) in ['Aline Mukendi', 'Jonas Kabeya'].indexed) {'id': 100 + i, 'name': n, 'university': 'UNIKIN', 'promotion': 'l2', 'slogan': 'Ensemble', 'programme': 'Un programme utile.', 'youtube_id': '', 'photo': false}]},
        {'id': 11, 'title': 'Délégués', 'seats': 2, 'allow_blank': true, 'conditions': '', 'candidates': [for (final (i, n) in ['Sarah Ilunga', 'Paul Tshala', 'Ruth Mbala'].indexed) {'id': 200 + i, 'name': n, 'university': 'UPC', 'promotion': 'l1', 'slogan': '', 'programme': 'Servir.', 'youtube_id': '', 'photo': false}]},
      ],
      'me': {'eligible': true, 'enrolled': enrole, 'voted': vote, 'token': jeton, 'candidatures': candidatures, 'inscription_ok': true}, 'stats': {'voters': 12, 'ballots': 5, 'eligible': 40}, 'results': resultats,
    };
Json message(int n, {String de = 'aline@exemple.test', String a = 'grace@exemple.test', bool lu = false, String corps = 'Le cours commence à 8 h.'}) => {
      'id': 'sm-$n', 'srv': n, 'from': de, 'from_name': de.startsWith('aline') ? 'Aline Mukendi' : 'Grâce Mbuyi', 'to': [a], 'people': [{'email': 'aline@exemple.test', 'name': 'Aline Mukendi', 'org': ''}], 'subject': 'Horaire $n', 'body': corps, 'date': iso(-n), 'read': [if (lu) a], 'trash': [],
    };
Json auditoire({Json? membre, bool confirme = true, Json? demande}) => {
      'year': '2026-2027', 'matricule': 'ETU-26-3635634-X', 'profile': {'university': 'Université de Kinshasa', 'filiere': 'Économie', 'promotion': 'l1', 'groupe': '', 'vacation': 'jour', 'confirmed': confirme, 'missing': [], 'suggestion': 'l2'}, 'membership': membre,
      'pending_request': demande, 'last_declined': null, 'candidature': null, 'promotions': {'l1': 'L1 / G1', 'l2': 'L2 / G2'}, 'vacations': {},
    };
Json membre(String role) => {'id': 5, 'name': 'L1 Économie · jour', 'university': 'Université de Kinshasa', 'role': role, 'members': 2, 'chef': {'name': 'Aline Mukendi', 'matricule': 'ETU-26-1111111-A'}};

class Serveur implements HttpClientAdapter {
  final reponses = <String, Object?>{
    '/notifications/': {'unread': 1, 'results': [{'id': 1, 'title': 'Place réservée', 'body': 'Votre billet est prêt.', 'link': '#/payer/ACT-1', 'created_at': iso(0), 'read': false}, {'id': 2, 'title': 'Page du site', 'body': '', 'link': '#/parametres', 'created_at': iso(-1), 'read': true}]},
    '/news/sync/': {'news': [actualite()], 'can_publish': false},
    '/news/7/comments/': {'comments': []},
    '/paiements/diffusion/': {'activities': [activite()]},
    '/paiements/a/ACT-1/': activite(),
    '/paiements/mine/': {'card': '', 'tickets': [billet], 'payments': []},
    '/valve/sync/': {'notices': [{'id': 'v-1', 'srv': 1, 'category': 'public', 'title': 'Calendrier des stages', 'description': 'À lire.', 'pinned': true, 'published_at': iso(-2), 'file': {'name': 'cal.pdf', 'kind': 'pdf', 'size': 340000}, 'publisher': 'Coordination', 'seen': false}]},
    '/elections/': {'elections': [election()]},
    '/elections/3/': election(),
    '/messages/sync/': {'messages': [message(1), message(2, lu: true)]},
    '/auditoires/me/': auditoire(),
    '/auditoires/communiques/': {'results': [], 'members': 2},
    '/auditoires/manage/': {'role': 'chef', 'requests': [{'id': 9, 'name': 'Paul Tshala', 'matricule': 'ETU-26-2222222-B', 'created_at': iso(0)}], 'members': [{'id': 1, 'name': 'Aline Mukendi', 'matricule': 'ETU-26-1111111-A', 'role': 'chef'}, {'id': 2, 'name': 'Ruth Mbala', 'matricule': 'ETU-26-3333333-C', 'role': 'membre'}]},
    '/auditoires/campagne/': {'campaign': null, 'hours': 72},
    '/campagnes/activation/': {'requests': []},
    '/campagnes/c/CAMP1/': {'name': 'Rentrée 2027', 'description': 'Accueil des nouveaux.', 'code': 'CAMP1', 'open': true, 'audience': 'etudiant', 'state': 'open', 'message': '', 'ends_at': iso(2), 'auditoire': {'name': 'L1 Économie', 'chef': 'Aline Mukendi'}},
    '/cohorte/carte/': {'step': 'matricule', 'card': null, 'message': ''},
  };

  /// Effet d'un envoi : modifie les réponses, puis renvoie le corps (ou une erreur).
  final envois = <String, Object? Function(Json corps)>{};
  /// Appelé une fois après une lecture : la suivante peut répondre autre chose.
  final apresLecture = <String, void Function()>{};
  final perdus = <String>{}, interdits = <String>{};
  final journal = <String>[];
  final corps = <String, Json>{};

  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? _) async {
    journal.add('${o.method} ${o.path}');
    ResponseBody rep(Object? d, [int code = 200]) => ResponseBody.fromString(jsonEncode(d), code, headers: {'content-type': ['application/json']});
    if (o.path == '/auth/refresh/') return rep({'access': 'a', 'user': moi});
    if (o.path == '/auth/me/' && o.method == 'GET') return rep(moi);
    if (interdits.contains(o.path)) return rep({'detail': 'Saisissez le code d’accès.'}, 403);
    if (o.method == 'GET') {
      final r = reponses.containsKey(o.path) ? rep(reponses[o.path]) : rep({'detail': 'Introuvable.'}, 404);
      apresLecture.remove(o.path)?.call();
      return r;
    }
    final cle = '${o.method} ${o.path}', c = switch (o.data) { final Map m => jsonDecode(jsonEncode(m)) as Json, final FormData f => <String, dynamic>{for (final x in f.fields) x.key: x.value}, _ => <String, dynamic>{} };
    corps[cle] = c;
    final r = envois[cle]?.call(c);
    if (perdus.contains(cle)) throw DioException.connectionError(requestOptions: o, reason: 'coupure');
    return r is (int, String) ? rep({'detail': r.$2}, r.$1) : r is (int, Map) ? rep(r.$2, r.$1) : rep(r ?? {'ok': true});
  }

  Json moi = {'id': 1, 'role': 'etudiant', 'email': 'grace@exemple.test', 'first_name': 'Grâce', 'last_name': 'Mbuyi', 'universite': 'Université de Kinshasa', 'filiere': 'Économie', 'niveau': 'bac1', 'inscription': 'validee', 'matricule': 'ETU-26-3635634-X'};
}

late Reference _listes;
late CoffreMemoire coffre;
Future<void> preparer() async {
  await initializeDateFormatting();
  final k = ProviderContainer();
  _listes = await k.read(referenceProvider.future);
  k.dispose();
}

Future<void> attendre(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

/// Ce que l'appareil photo lira.
var qrMontre = '';
Future<void> ouvrir(WidgetTester t, Serveur s, String lieu, {Brightness mode = Brightness.light}) async {
  t.view
    ..physicalSize = const Size(360, 640)
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final k = ProviderContainer(overrides: [apiProvider.overrideWithValue(Api(base: 'https://exemple.test/api', coffre: coffre, adaptateur: s)), coffreProvider.overrideWithValue(coffre), referenceProvider.overrideWith((_) => _listes), appareilProvider.overrideWithValue((lu) => Center(child: TextButton(onPressed: () => lu(qrMontre), child: const Text('viser'))))]);
  addTearDown(k.dispose);
  k.listen(sessionProvider, (_, _) {});
  await t.pump(const Duration(milliseconds: 50));
  // Le vrai routeur de l'application : les adresses sont vérifiées en même temps.
  final routeur = k.read(routeurProvider);
  await t.pumpWidget(UncontrolledProviderScope(
      container: k,
      child: MaterialApp.router(theme: theme(mode), routerConfig: routeur, scaffoldMessengerKey: messager, builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.3), disableAnimations: true), child: w!))));
  await attendre(t);
  if (lieu != R.accueil) {
    routeur.push<void>(lieu);
    await attendre(t);
  }
}

/// Fait défiler jusqu'à [f] : une longue liste ne construit que ce qui est proche de l'écran.
Future<void> approcher(WidgetTester t, Finder f) async {
  for (var i = 0; i < 20 && f.evaluate().isEmpty; i++) {
    await t.drag(find.byType(ListView).last, const Offset(0, -300), warnIfMissed: false);
    await attendre(t);
  }
}

/// Revient en haut de la liste.
Future<void> remonter(WidgetTester t) async {
  await t.drag(find.byType(ListView).last, const Offset(0, 5000), warnIfMissed: false);
  await attendre(t);
}

Future<void> toucher(WidgetTester t, String x) async {
  await approcher(t, find.text(x));
  final f = find.text(x).last;
  await t.ensureVisible(f);
  await attendre(t);
  await t.tap(f);
  await attendre(t);
}

Future<void> saisir(WidgetTester t, String libelle, String v) async {
  final f = find.descendant(of: find.byWidgetPredicate((w) => w is Champ && w.libelle == libelle), matching: find.byType(TextField));
  await t.ensureVisible(f);
  await t.enterText(f, v);
  await attendre(t);
}

Future<void> passer(WidgetTester t) async {
  await t.pump(const Duration(seconds: 5));
  await attendre(t);
}

Finder vu(String x) => find.text(x, skipOffstage: false);
Finder contient(String x) => find.textContaining(x, skipOffstage: false);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(preparer);
  setUp(() => coffre = CoffreMemoire('jeton'));

  group('données', () {
    test('un lien du site ouvre le bon écran', () {
      expect(adresseDe('#/payer/ABC'), '/activites/ABC');
      expect(adresseDe('#/e-valve?t=auditoire'), R.auditoire);
      expect(adresseDe('#/e-valve'), R.valve);
      expect(adresseDe('#/elections?id=3'), '/elections/3');
      expect(adresseDe('#/actualites?id=sn-7'), '/actualites/7');
      expect(adresseDe('#/points?tab=missions'), '/points?tab=missions');
      expect(adresseDe('#/admin/referentiels'), isNull);
      expect(adresseDe('https://ailleurs.test'), isNull);
    });
    test('code de campagne depuis le code ou le lien', () {
      expect(codeCampagne(' camp1 '), 'CAMP1');
      expect(codeCampagne('https://stepup.oyobiso.org/c/camp1?x=1'), 'CAMP1');
      expect(codeCampagne('https://stepup.oyobiso.org/app.html#/campagne/camp1'), 'CAMP1');
    });
    test('vidéo YouTube', () {
      expect(videoYoutube('https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=3'), 'dQw4w9WgXcQ');
      expect(videoYoutube('https://youtu.be/dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
      expect(videoYoutube('https://exemple.test/video'), isNull);
    });
    test('bulletin : un seul choix remplace, plusieurs choix plafonnés', () {
      final e = Election(election()), b = Bulletin();
      final [p, d] = e.postes;
      expect(b.manquants(e).map((x) => x.titre), ['Président(e)']);
      expect(b.basculer(p, 100) && b.basculer(p, 101), isTrue);
      expect(b.pour(p), [101]);
      expect(b.basculer(d, 200) && b.basculer(d, 201), isTrue);
      expect(b.basculer(d, 202), isFalse);
      expect(b.corps(e), {'10': [101], '11': [200, 201]});
    });
    test('urne : la chaîne est refaite sur le téléphone', () {
      String h(int n, String avant, String recu, String choix) => sha256.convert(utf8.encode('3|$n|$avant|$recu|$choix')).toString();
      final h1 = h(1, 'g', 'R-1', '{"10":[100],"9":[]}'), h2 = h(2, h1, 'R-2', '{"10":[101],"9":[5]}');
      Json urne(int voix) => {'election': 3, 'genesis': 'g', 'closed': true, 'total': 2, 'valid': true, 'ballots': [{'seq': 1, 'receipt': 'R-1', 'hash': h1, 'prev_hash': 'g', 'choices': {'9': [], '10': [100]}}, {'seq': 2, 'receipt': 'R-2', 'hash': h2, 'prev_hash': h1, 'choices': {'9': [5], '10': [voix]}}]};
      expect(Urne(urne(101)).verifier(), isNull);
      expect(Urne(urne(100)).verifier(), 2);
      expect(Urne(urne(101)).cherche(' r-2 ')?['seq'], 2);
    });
    test('messages : dossiers, lecture et contacts', () {
      final b = Messagerie({'messages': [message(1), message(2, de: 'grace@exemple.test', a: 'aline@exemple.test'), message(3, de: 'notifications@stepup.example')]}, 'Grace@exemple.test');
      expect(b.dans(Dossier.recus).map((m) => m.id), [1, 3]);
      expect(b.dans(Dossier.envoyes).map((m) => m.id), [2]);
      expect(b.nonLus, 2);
      expect(b.contacts, {'aline@exemple.test': 'Aline Mukendi'});
      expect(b.tous.last.automatique, isTrue);
    });
  });

  testWidgets('accueil : les modules et la cloche', (t) async {
    final s = Serveur();
    await ouvrir(t, s, R.accueil);
    await t.tap(find.bySemanticsLabel('Ouvrir le menu'));
    await attendre(t);
    for (final x in ['Mon auditoire', 'Actualités', 'e-Valve', 'Activités et billets', 'Élections', 'Messages', 'Rejoindre une campagne']) {
      expect(find.text(x), findsWidgets, reason: x);
    }
    await t.tap(find.bySemanticsLabel('Fermer le menu').last);
    await attendre(t);
    await t.tap(find.bySemanticsLabel(RegExp('Notifications non lues')));
    await attendre(t);
    expect(find.text('Place réservée'), findsOneWidget);
    await toucher(t, 'Place réservée');
    expect(s.corps['POST /notifications/read/'], {'ids': [1]});
    expect(find.text('Atelier de rédaction du CV'), findsOneWidget);
  });

  testWidgets('notification d’une page du site : proposée sur le site', (t) async {
    await ouvrir(t, Serveur(), R.notifications);
    await toucher(t, 'Page du site');
    expect(find.text('Ouvrir sur le site ?'), findsOneWidget);
  });

  testWidgets('actualité : lecture, j’aime, commentaire à la réponse perdue', (t) async {
    final s = Serveur();
    s.envois['POST /news/7/'] = (c) => {'news': actualite()..['viewed'] = true..['social'] = {'likes': c['action'] == 'like' ? 3 : 2, 'liked': c['action'] == 'like', 'comments': 0, 'shares': {'total': 0}}};
    s.envois['POST /news/7/comments/'] = (c) {
      s.reponses['/news/7/comments/'] = {'comments': [{'id': 1, 'author': 'Grâce Mbuyi', 'role': 'etudiant', 'body': c['body'], 'created_at': iso(0), 'can_delete': true}]};
      return null;
    };
    s.perdus.add('POST /news/7/comments/');
    await ouvrir(t, s, R.actualites);
    await toucher(t, 'Bourses d’été ouvertes');
    expect(contient('Second paragraphe.'), findsOneWidget);
    await toucher(t, 'J’aime · 2');
    expect(vu('J’aime · 3'), findsOneWidget);
    await saisir(t, 'Votre commentaire', 'Merci !');
    await toucher(t, 'Publier');
    expect(vu('Commentaire publié.'), findsWidgets);
    expect(s.journal.where((x) => x == 'POST /news/7/comments/'), hasLength(1));
    expect(vu('Commentaires (1)'), findsOneWidget);
  });

  testWidgets('sondage : vote puis résultats', (t) async {
    final s = Serveur();
    s.reponses['/news/sync/'] = {'news': [actualite(sondage: true)]};
    s.envois['POST /news/7/'] = (c) {
      final n = actualite(sondage: true)..['viewed'] = true;
      if (c['action'] == 'vote') n['poll'] = {...n['poll'] as Json, 'voted': [2], 'show': true, 'voters': 5, 'options': [{'id': 1, 'label': 'Le matin', 'pct': 40}, {'id': 2, 'label': 'Le soir', 'pct': 60}]};
      return {'news': n};
    };
    await ouvrir(t, s, R.actualite('7'));
    await toucher(t, 'Voter');
    expect(vu('Choisissez une réponse.'), findsOneWidget);
    await toucher(t, 'Le matin');
    await toucher(t, 'Le soir');
    await toucher(t, 'Voter');
    expect(s.corps['POST /news/7/'], {'action': 'vote', 'options': [2]});
    expect(vu('60\u00a0%'), findsOneWidget);
  });

  testWidgets('activité gratuite : réserver puis présenter le billet', (t) async {
    final s = Serveur();
    s.envois['POST /paiements/a/ACT-1/reserve/'] = (_) {
      s.reponses['/paiements/a/ACT-1/'] = activite(billet: billet);
      return {};
    };
    await ouvrir(t, s, R.activites);
    expect(find.text('Atelier de rédaction du CV'), findsOneWidget, reason: 'annoncée à quatre endroits, montrée une fois');
    await toucher(t, 'Atelier de rédaction du CV');
    await toucher(t, 'Réserver ma place');
    await passer(t);
    await toucher(t, 'Présenter mon billet');
    expect(find.byType(CodeQr), findsOneWidget);
    expect(vu('KEY-ABCD-1234'), findsOneWidget);
  });

  testWidgets('mes billets', (t) async {
    await ouvrir(t, Serveur(), R.activites, mode: Brightness.dark);
    await toucher(t, 'Mes billets');
    expect(vu('Atelier de rédaction du CV'), findsOneWidget);
  });

  testWidgets('e-Valve : avis et passage à l’établissement', (t) async {
    await ouvrir(t, Serveur(), R.valve);
    expect(vu('Calendrier des stages'), findsOneWidget);
    await toucher(t, 'Mon établissement');
    expect(vu('Aucun avis pour le moment'), findsOneWidget);
  });

  group('élections', () {
    Future<void> remplir(WidgetTester t) async {
      await toucher(t, 'Voter');
      expect(contient('Choix obligatoire pour'), findsOneWidget);
      await toucher(t, 'Jonas Kabeya');
      await toucher(t, 'Relire mon bulletin');
      expect(vu('Vote blanc'), findsOneWidget);
      await saisir(t, 'Mon jeton de vote', 'vote-abcd-1234');
    }

    testWidgets('voter, puis reçu', (t) async {
      final s = Serveur();
      s.envois['POST /elections/3/vote/'] = (_) => {'receipt': 'R-AAAA-BBBB-CC', 'seq': 6, 'hash': 'f' * 64};
      await ouvrir(t, s, R.election('3'));
      await remplir(t);
      await toucher(t, 'Valider mon vote');
      expect(s.corps['POST /elections/3/vote/'], {'token': 'VOTE-ABCD-1234', 'choices': {'10': [101], '11': []}});
      expect(vu('R-AAAA-BBBB-CC'), findsOneWidget);
      expect(coffre.secours, isEmpty, reason: 'rien du vote ne reste sur le téléphone');
    });

    testWidgets('réponse perdue : le vote enregistré est reconnu, sans second envoi', (t) async {
      final s = Serveur();
      s.envois['POST /elections/3/vote/'] = (_) {
        s.reponses['/elections/3/'] = election(vote: true);
        return null;
      };
      s.perdus.add('POST /elections/3/vote/');
      await ouvrir(t, s, R.election('3'));
      await remplir(t);
      await toucher(t, 'Valider mon vote');
      expect(vu('A voté !'), findsOneWidget);
      expect(contient('seul le reçu manque'), findsOneWidget);
    });

    testWidgets('jeton refusé : le bulletin reste en place', (t) async {
      final s = Serveur();
      s.envois['POST /elections/3/vote/'] = (_) => (409, 'Jeton de vote incorrect.');
      await ouvrir(t, s, R.election('3'));
      await remplir(t);
      await toucher(t, 'Valider mon vote');
      expect(vu('Jeton de vote incorrect.'), findsOneWidget);
      expect(contient('Jonas Kabeya'), findsWidgets);
    });

    testWidgets('déjà voté ailleurs : ce second bulletin n’est pas présenté comme compté', (t) async {
      final s = Serveur();
      s.envois['POST /elections/3/vote/'] = (_) {
        s.reponses['/elections/3/'] = election(vote: true);
        return (409, 'Vous avez déjà voté : le vote est unique.');
      };
      await ouvrir(t, s, R.election('3'));
      await remplir(t);
      await toucher(t, 'Valider mon vote');
      expect(vu('A voté !'), findsNothing);
      expect(contient('le vote est unique'), findsOneWidget);
    });

    testWidgets('code d’accès demandé : retour à la liste', (t) async {
      final s = Serveur()..reponses.remove('/elections/3/');
      s.interdits.add('/elections/3/');
      await ouvrir(t, s, R.election('3'));
      await toucher(t, 'Voir les élections');
      expect(vu('J’ai un code d’accès'), findsOneWidget);
    });

    testWidgets('jeton caché, puis noté', (t) async {
      final s = Serveur()..reponses['/elections/3/'] = election(jeton: 'VOTE-ABCD-1234');
      await ouvrir(t, s, R.election('3'));
      expect(vu('VOTE-ABCD-1234'), findsNothing);
      await toucher(t, 'Afficher mon jeton');
      expect(vu('VOTE-ABCD-1234'), findsOneWidget);
      await toucher(t, 'J’ai noté mon jeton');
      await toucher(t, 'Oui, je l’ai noté');
      expect(s.journal, contains('POST /elections/3/jeton/'));
    });

    testWidgets('candidature : contrôle, puis brouillon repris', (t) async {
      final s = Serveur()..reponses['/elections/3/'] = election(phase: 'candidatures');
      await ouvrir(t, s, R.election('3'));
      await toucher(t, 'Ma candidature');
      await saisir(t, 'Programme', 'Trop court');
      await toucher(t, 'Déposer ma candidature');
      expect(contient('30 caractères'), findsOneWidget);
      await t.pump(const Duration(seconds: 2));
      expect(coffre.secours['candidature_1_3'], contains('Trop court'));
    });

    testWidgets('résultats et urne', (t) async {
      final s = Serveur();
      s.reponses['/elections/3/'] = election(phase: 'resultats', resultats: [{'post': 10, 'title': 'Président(e)', 'seats': 1, 'blank': 0, 'tie': false, 'candidates': [{'id': 101, 'name': 'Jonas Kabeya', 'votes': 3, 'share': 60.0, 'elected': true}]}]);
      s.reponses['/elections/3/urne/'] = {'election': 3, 'genesis': 'g', 'closed': true, 'total': 1, 'valid': true, 'broken_at': null, 'ballots': [{'seq': 1, 'receipt': 'R-AAAA', 'hash': 'a' * 64, 'prev_hash': 'g', 'choices': {}}]};
      await ouvrir(t, s, R.election('3'));
      expect(vu('Jonas Kabeya · élu(e)'), findsOneWidget);
      await saisir(t, 'Mon reçu', 'r-aaaa');
      await toucher(t, 'Retrouver mon bulletin');
      expect(contient('bien dans l’urne'), findsOneWidget);
      await toucher(t, 'Contrôler l’urne sur mon téléphone');
      expect(contient('Rupture de la chaîne'), findsOneWidget, reason: 'empreinte fausse');
      expect(s.journal.where((x) => x.contains('urne')), everyElement('GET /elections/3/urne/'), reason: 'le reçu ne part pas');
    });
  });

  group('messages', () {
    testWidgets('lire puis répondre, réponse perdue', (t) async {
      final s = Serveur();
      s.envois['POST /messages/'] = (c) {
        s.reponses['/messages/sync/'] = {'messages': [message(1, lu: true), {...message(9, de: 'grace@exemple.test', a: 'aline@exemple.test', corps: '${c['body']}'), 'subject': c['subject']}]};
        return null;
      };
      s.perdus.add('POST /messages/');
      await ouvrir(t, s, R.messages);
      await toucher(t, 'Horaire 1');
      expect(s.corps['POST /messages/1/etat/'], {'read': true});
      await toucher(t, 'Répondre');
      await saisir(t, 'Message', 'Bien reçu.');
      await toucher(t, 'Envoyer');
      expect(s.corps['POST /messages/'], {'to': ['aline@exemple.test'], 'subject': 'Re : Horaire 1', 'body': 'Bien reçu.'});
      expect(vu('Message envoyé.'), findsWidgets);
    });

    testWidgets('sans destinataire : rien ne part', (t) async {
      final s = Serveur();
      await ouvrir(t, s, R.messages);
      await toucher(t, 'Écrire un message');
      await toucher(t, 'Envoyer');
      expect(vu('Choisissez un destinataire.'), findsOneWidget);
      expect(s.journal, isNot(contains('POST /messages/')));
    });
  });

  group('auditoire', () {
    testWidgets('confirmer sa promotion avec la suggestion', (t) async {
      final s = Serveur()..reponses['/auditoires/me/'] = auditoire(confirme: false);
      await ouvrir(t, s, R.auditoire);
      // Le CP d'abord ; remplir soi-même seulement s'il n'est pas encore là.
      expect(vu('Scanner le QR du CP'), findsOneWidget);
      expect(vu('Me porter candidat'), findsNothing);
      await toucher(t, 'Mon CP n’est pas encore sur STEP-Up');
      expect(vu('L2 / G2'), findsOneWidget);
      await toucher(t, 'Confirmer ma promotion');
      expect(s.corps['POST /auditoires/profile/']?['promotion'], 'l2');
    });

    testWidgets('chercher son CP, vérifier, demander', (t) async {
      final s = Serveur();
      s.envois['POST /auditoires/lookup/'] = (_) => {'chef': 'Aline Mukendi', 'role': 'Chef', 'matricule': 'ETU-26-1111111-A', 'auditoire': 'L1', 'university': 'Université de Kinshasa', 'filiere': 'Sciences économiques', 'promotion': 'L1 / G1', 'vacation': 'Vacation jour', 'groupe': '', 'same_university': true, 'corrections': [{'field': 'Filière', 'mine': 'Économie', 'his': 'Sciences économiques'}], 'members': 2};
      await ouvrir(t, s, R.auditoire);
      await saisir(t, 'Matricule ou téléphone du CP', '0820000000');
      await toucher(t, 'Rechercher mon CP');
      expect(contient('Votre profil sera corrigé'), findsOneWidget);
      await toucher(t, 'Oui, envoyer ma demande');
      expect(s.corps['POST /auditoires/requests/'], {'q': 'ETU-26-1111111-A', 'confirm': true});
    });

    testWidgets('QR code du CP : sa campagne s’ouvre, puis le profil suit le sien', (t) async {
      final s = Serveur()..reponses['/auditoires/me/'] = auditoire(confirme: false);
      s.envois['POST /campagnes/c/CAMP1/join/'] = (_) => {'joined': true, 'already': false, 'auditoire': {'status': 'pending', 'name': 'L1', 'chef': 'Aline Mukendi', 'corrections': [{'field': 'Filière', 'mine': 'Éco', 'his': 'Sciences économiques'}]}};
      await ouvrir(t, s, R.auditoire);
      qrMontre = 'https://autre-site.test/menu';
      await toucher(t, 'Scanner le QR du CP');
      await toucher(t, 'viser');
      expect(contient('n’est pas celui d’un CP'), findsOneWidget);
      qrMontre = 'https://stepup.oyobiso.org/c/camp1';
      await toucher(t, 'viser');
      expect(s.journal, isNot(contains('POST /campagnes/c/CAMP1/join/')), reason: 'rien sans confirmation');
      await toucher(t, 'Rejoindre');
      expect(vu('Votre profil suit maintenant celui de votre CP'), findsOneWidget);
      expect(vu('Sciences économiques'), findsOneWidget);
    });

    testWidgets('QR code de la carte du CP : son matricule est cherché', (t) async {
      final s = Serveur();
      s.envois['POST /auditoires/lookup/'] = (_) => {'chef': 'Aline Mukendi', 'matricule': 'ETU-26-1111111-A', 'university': 'Université de Kinshasa', 'filiere': 'Économie', 'promotion': 'L1 / G1', 'vacation': '', 'groupe': '', 'members': 3, 'same_university': true, 'corrections': []};
      await ouvrir(t, s, R.auditoire);
      qrMontre = 'ETU-26-1111111-A';
      await toucher(t, 'Scanner le QR du CP');
      await toucher(t, 'viser');
      expect(s.corps['POST /auditoires/lookup/'], {'q': 'ETU-26-1111111-A'});
      expect(vu('Oui, envoyer ma demande'), findsOneWidget);
    });

    testWidgets('inscription en attente : le QR code du CP est proposé dès l’accueil', (t) async {
      final s = Serveur()..moi.addAll({'inscription': 'attente', 'matricule': null, 'cp_validated_at': null});
      await ouvrir(t, s, R.accueil);
      qrMontre = 'https://stepup.oyobiso.org/c/camp1';
      await toucher(t, 'Scanner le QR du CP');
      await toucher(t, 'viser');
      expect(vu('Rentrée 2027'), findsOneWidget);
    });

    testWidgets('membre : communiqués, sans gestion', (t) async {
      final s = Serveur()..reponses['/auditoires/me/'] = auditoire(membre: membre('membre'));
      s.reponses['/auditoires/communiques/'] = {'members': 2, 'results': [{'id': 4, 'kind': 'postit', 'title': '', 'text': 'Cours annulé demain.', 'color': 'rose', 'pinned': false, 'created_at': iso(0), 'expires_at': null, 'author': 'Aline Mukendi', 'read': false}, {'id': 5, 'kind': 'file', 'title': 'Horaire', 'text': '', 'pinned': true, 'created_at': iso(0), 'author': 'Aline Mukendi', 'file_kind': 'pdf', 'file_name': 'horaire.pdf', 'file_size': 2048, 'read': true}]};
      await ouvrir(t, s, R.auditoire, mode: Brightness.dark);
      expect(vu('Cours annulé demain.'), findsOneWidget);
      expect(vu('Horaire'), findsOneWidget);
      expect(vu('Espace CP'), findsNothing);
      expect(vu('Épingler'), findsNothing);
      expect(s.journal, contains('POST /auditoires/communiques/4/'));
      expect(s.journal, isNot(contains('GET /auditoires/manage/')));
    });

    testWidgets('CP : accepter, refuser avec un motif, lancer la campagne', (t) async {
      final s = Serveur()..reponses['/auditoires/me/'] = auditoire(membre: membre('chef'));
      s.envois['POST /auditoires/campagne/'] = (_) {
        s.reponses['/auditoires/campagne/'] = {'campaign': {'code': 'CAMP9', 'state': 'open', 'starts_at': iso(0), 'ends_at': iso(3), 'signups': 0, 'pending': 0}, 'hours': 72};
        return null;
      };
      await ouvrir(t, s, R.auditoire);
      expect(vu('1 demande(s) à valider'), findsOneWidget);
      await toucher(t, 'Espace CP');
      await toucher(t, 'Refuser');
      await toucher(t, 'Refuser la demande');
      expect(vu('Indiquez un motif.'), findsOneWidget);
      await saisir(t, 'Motif du refus', 'Autre promotion');
      await toucher(t, 'Refuser la demande');
      expect(s.corps['POST /auditoires/requests/9/decide/'], {'accept': false, 'motif': 'Autre promotion'});
      await passer(t);
      await toucher(t, 'Accepter');
      expect(s.corps['POST /auditoires/requests/9/decide/']?['accept'], isTrue);
      await passer(t);
      await toucher(t, 'Lancer une campagne de 72 heures');
      expect(vu('CAMP9'), findsOneWidget);
      await passer(t);
      await remonter(t);
      await toucher(t, 'Liste des étudiants');
      await toucher(t, 'Nommer adjoint');
      expect(s.journal, contains('POST /auditoires/members/2/adjoint/'));
    });

    testWidgets('CP : réponse perdue, le communiqué n’est publié qu’une fois ; épingler deux fois ne s’annule pas', (t) async {
      final s = Serveur()..reponses['/auditoires/me/'] = auditoire(membre: membre('chef'));
      s.envois['POST /auditoires/communiques/'] = (c) {
        s.reponses['/auditoires/communiques/'] = {'members': 2, 'results': [{'id': 8, 'kind': 'postit', 'title': '', 'text': c['text'], 'color': 'jaune', 'pinned': false, 'created_at': iso(0), 'author': 'Moi', 'read': true}]};
        return null;
      };
      s.perdus.add('POST /auditoires/communiques/');
      await ouvrir(t, s, R.auditoire);
      await toucher(t, 'Post-it');
      await saisir(t, 'Texte du post-it', 'Examen lundi.');
      await toucher(t, 'Publier');
      expect(vu('Communiqué publié.'), findsWidgets);
      expect(s.journal.where((x) => x == 'POST /auditoires/communiques/'), hasLength(1));
      await passer(t);
      final e = find.text('Épingler');
      await t.ensureVisible(e);
      await attendre(t);
      await t.tap(e);
      await t.tap(e);
      await attendre(t);
      expect(s.journal.where((x) => x == 'POST /auditoires/communiques/8/'), hasLength(1));
    });

    testWidgets('CP : publier un post-it', (t) async {
      final s = Serveur()..reponses['/auditoires/me/'] = auditoire(membre: membre('chef'));
      await ouvrir(t, s, R.auditoire);
      await toucher(t, 'Post-it');
      await toucher(t, 'Publier');
      expect(vu('Écrivez le texte du post-it.'), findsOneWidget);
      await saisir(t, 'Texte du post-it', 'Rendez-vous à 8 h.');
      await toucher(t, 'Publier');
      expect(s.corps['POST /auditoires/communiques/'], containsPair('text', 'Rendez-vous à 8 h.'));
    });
  });

  testWidgets('campagne : le code, ce que c’est, puis la confirmation', (t) async {
    final s = Serveur();
    s.envois['POST /campagnes/c/CAMP1/join/'] = (_) => {'joined': true, 'already': false, 'auditoire': {'status': 'pending', 'name': 'L1', 'chef': 'Aline Mukendi'}};
    await ouvrir(t, s, R.campagneVide);
    await saisir(t, 'Code ou lien', 'https://stepup.oyobiso.org/c/camp1');
    await toucher(t, 'Rechercher');
    expect(vu('Rentrée 2027'), findsOneWidget);
    expect(s.journal, isNot(contains('POST /campagnes/c/CAMP1/join/')), reason: 'rien sans confirmation');
    await toucher(t, 'Rejoindre');
    expect(contient('Votre demande est envoyée à votre CP'), findsOneWidget);
  });
}
