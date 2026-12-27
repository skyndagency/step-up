import 'package:flutter_test/flutter_test.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/memoire.dart';
import 'package:stepup_mobile/core/reseau.dart';
import 'package:stepup_mobile/features/scanner/sans_reseau.dart';

import 'hors_ligne_test.dart' hide main;
import 'vie_etudiante_test.dart' hide main;

const _sel = 'sel';
Json billetDe(int n, String nom, {String? entre, bool annule = false, bool carte = true, String? matricule}) =>
    {'k': empreinte(_sel, 'K-AAAA-000$n'), 'n': nom, 'u': 'UPC', 'p': 'l1', 'c': [if (matricule != null) empreinte(_sel, matricule)], 'r': carte, if (annule) 'x': true, 'e': ?entre};

ServeurCoupe serveur() => ServeurCoupe()
  ..reponses['/paiements/scan/'] = {'activities': [{'id': 7, 'code': 'ACT7', 'title': 'Formation Excel', 'starts_at': iso(0), 'place': 'Salle 12', 'paid': 4, 'entered': 1}]}
  ..reponses['/paiements/scan/7/'] = {
    'activity': 7, 'salt': _sel,
    'tickets': [
      billetDe(1, 'Paul Tshala', matricule: 'ETU-26-1111111-A'),
      billetDe(2, 'Ruth Mbala', carte: false, matricule: 'ETU-26-2222222-B'),
      billetDe(3, 'Jonas Kabeya', entre: iso(0)),
      billetDe(4, 'Sarah Ilunga', annule: true),
      billetDe(5, 'Aline Mukendi'),
    ],
  };

Future<void> code(WidgetTester t, String x) async {
  await toucher(t, 'Saisir le code à la main');
  await saisir(t, 'Code du billet ou matricule', x);
  await toucher(t, 'Vérifier');
}

Future<void> suivant(WidgetTester t) => toucher(t, 'Touchez l’écran pour continuer');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prelude);
  setUp(() {
    coffre = CoffreMemoire('jeton');
    memoire = MemoireVive();
  });

  test('lecture d’un code et empreinte : mêmes règles que le serveur', () {
    expect(codeLu(' https://stepup.oyobiso.org/k/k-aaaa-0001/ '), 'K-AAAA-0001');
    expect(codeLu('ETU-26-4827391-H · C1'), 'ETU-26-4827391-H');
    expect(codeLu('https://x.test/?k=k-1'), 'K-1');
    expect(codeLu('  '), '');
    // Valeur calculée par backend/paiements/services.py, empreinte('sel', 'K-AAAA-0001').
    expect(empreinte('sel', 'K-AAAA-0001'), '78a88fb1f3b3c8fc4640bf945d59cde4');
  });

  testWidgets('réseau coupé : contrôle avec la liste, puis envoi une seule fois au retour', (t) async {
    final s = serveur();
    final k = await lancer(t, s, R.scanner);
    expect(contient('Prêt sans réseau'), findsOneWidget);
    await toucher(t, 'Formation Excel');
    s.coupe = true;
    k.read(reseauProvider.notifier).verifier().ignore();
    await attendre(t);
    expect(contient('Sans réseau : contrôle avec la liste'), findsOneWidget);
    await code(t, 'k-aaaa-0001');
    expect(vu('Entrée acceptée'), findsOneWidget);
    expect(vu('Paul Tshala'), findsOneWidget);
    expect(contient('Contrôlé sans réseau'), findsOneWidget);
    await suivant(t);
    expect(vu('2 / 4'), findsOneWidget);
    await code(t, 'ETU-26-1111111-A · C1');
    expect(vu('Déjà entré'), findsOneWidget, reason: 'même personne, par sa carte');
    await suivant(t);
    await code(t, 'K-AAAA-0003');
    expect(vu('Déjà entré'), findsOneWidget);
    await suivant(t);
    await code(t, 'ETU-26-2222222-B');
    expect(contient('Carte de membre non réglée'), findsOneWidget);
    await suivant(t);
    await code(t, 'K-AAAA-0004');
    expect(vu('Participation annulée par la Coordination.'), findsOneWidget);
    await suivant(t);
    await code(t, 'K-ZZZZ-9999');
    expect(vu('Billet introuvable'), findsOneWidget);
    await suivant(t);
    expect(s.fois('POST /paiements/scan/'), 0);
    expect(contient('1 entrée(s) à envoyer'), findsWidgets);

    s.envois['POST /paiements/scan/7/'] = (c) => {'results': [for (final e in c['entries'] as List) {'h': e['h'], 'result': 'ok'}]};
    s.coupe = false;
    k.read(reseauProvider.notifier).verifier().ignore();
    await attendre(t);
    expect(s.fois('POST /paiements/scan/7/'), 1);
    expect((s.corps['POST /paiements/scan/7/']!['entries'] as List).single['h'], empreinte(_sel, 'K-AAAA-0001'));
    expect(k.read(entreesLocalesProvider).attente, isEmpty);
    expect(coffre.secours, isEmpty);
    // La liste redemandée aussitôt ne fait pas oublier l'entrée, même si le serveur a répondu avant de l'enregistrer.
    await code(t, 'K-AAAA-0001');
    expect(vu('Déjà entré'), findsOneWidget);
    expect(s.fois('POST /paiements/scan/'), 0);
    await suivant(t);
    await passer(t);
  });

  testWidgets('application relancée sans réseau : liste et entrées retrouvées, double signalé', (t) async {
    final s = serveur();
    var k = await lancer(t, s, R.scanner);
    await toucher(t, 'Formation Excel');
    s.coupe = true;
    k.read(reseauProvider.notifier).verifier().ignore();
    await attendre(t);
    await code(t, 'K-AAAA-0005');
    await suivant(t);
    await passer(t);
    k = await lancer(t, s, R.scanner);
    expect(contient('1 entrée(s) faites sans réseau'), findsOneWidget);
    await toucher(t, 'Formation Excel');
    await code(t, 'K-AAAA-0005');
    expect(vu('Déjà entré'), findsOneWidget);
    await suivant(t);
    s.envois['POST /paiements/scan/7/'] = (c) => {'results': [{'h': (c['entries'] as List).single['h'], 'result': 'double', 'name': 'Aline Mukendi', 'at': iso(0), 'by': 'Autre'}]};
    s.coupe = false;
    k.read(reseauProvider.notifier).verifier().ignore();
    await attendre(t);
    await t.tap(find.bySemanticsLabel('Retour').last);
    await attendre(t);
    expect(vu('À vérifier : 1'), findsOneWidget);
    expect(contient('Billet déjà utilisé ailleurs'), findsOneWidget);
    await toucher(t, 'J’ai vu');
    expect(vu('À vérifier : 1'), findsNothing);
    expect(coffre.secours, isEmpty);
    await passer(t);
  });

  testWidgets('serveur sans réponse : la liste prend le relais, l’envoi le dit', (t) async {
    final s = serveur()..perdus.add('POST /paiements/scan/')..perdus.add('POST /paiements/scan/7/');
    final k = await lancer(t, s, R.scanner);
    await toucher(t, 'Formation Excel');
    await code(t, 'K-AAAA-0001');
    expect(contient('Contrôlé sans réseau'), findsOneWidget);
    await suivant(t);
    expect(k.read(entreesLocalesProvider).attente.single.perdue, isTrue);
    k.read(entreesLocalesProvider.notifier).partir().ignore();
    await attendre(t);
    expect((s.corps['POST /paiements/scan/7/']!['entries'] as List).single['lost'], isTrue);
    expect(k.read(entreesLocalesProvider).attente, hasLength(1), reason: 'réponse perdue : gardée');
    // Accès retiré entre-temps : rien ne s'efface tout seul.
    s.perdus.clear();
    s.envois['POST /paiements/scan/7/'] = (_) => (403, 'Vous n\'êtes pas chargé de l\'accueil de cette activité.');
    k.read(entreesLocalesProvider.notifier).partir().ignore();
    await attendre(t);
    expect(k.read(entreesLocalesProvider).attente.single.erreur, isNotEmpty);
    await passer(t);
  });

  testWidgets('serveur trop lent : la file n’attend pas plus de six secondes', (t) async {
    final s = serveur();
    final k = await lancer(t, s, R.scanner);
    await toucher(t, 'Formation Excel');
    s.lent = const Duration(seconds: 12);
    s.envois['POST /paiements/scan/'] = (_) => {'result': 'ok', 'name': 'Paul Tshala', 'at': iso(0)};
    await code(t, 'K-AAAA-0001');
    expect(vu('Entrée acceptée'), findsNothing);
    await t.pump(const Duration(seconds: 6));
    await attendre(t);
    expect(contient('Contrôlé sans réseau'), findsOneWidget);
    expect(k.read(entreesLocalesProvider).attente.single.perdue, isTrue);
    // La réponse arrivée trop tard ne change rien à l'écran.
    await t.pump(const Duration(seconds: 10));
    await attendre(t);
    expect(vu('Saisir le code à la main'), findsOneWidget);
    s.lent = null;
    await t.pump(const Duration(seconds: 30));
    await passer(t);
  });

  testWidgets('accès retiré : les entrées restent visibles depuis l’accueil', (t) async {
    final s = serveur();
    coffre.secours['entrees-1'] = '{"attente":[{"a":7,"k":"x","le":"2026-12-27T10:00:00Z","p":false,"err":"Accès retiré."}],"soucis":[]}';
    s.reponses['/paiements/scan/'] = {'activities': []};
    final k = await lancer(t, s);
    await toucher(t, 'Scanner les entrées');
    expect(contient('1 entrée(s) refusée(s) par le serveur.'), findsOneWidget);
    await toucher(t, 'Effacer ces entrées');
    expect(k.read(entreesLocalesProvider).attente, isEmpty);
    expect(coffre.secours, isEmpty);
    await passer(t);
  });

  testWidgets('billet pris après la liste, réponse perdue : le second essai le dit', (t) async {
    final s = serveur()..perdus.add('POST /paiements/scan/');
    final k = await lancer(t, s, R.scanner);
    await toucher(t, 'Formation Excel');
    await code(t, 'K-AAAA-0009');
    expect(vu('Billet introuvable'), findsOneWidget);
    await suivant(t);
    s.perdus.clear();
    k.read(reseauProvider.notifier).verifier().ignore();
    await attendre(t);
    s.envois['POST /paiements/scan/'] = (_) => {'result': 'already', 'reason': 'Déjà entré.', 'name': 'Neuf', 'at': iso(0)};
    await code(t, 'K-AAAA-0009');
    expect(contient('votre essai précédent'), findsOneWidget);
    await suivant(t);
    await passer(t);
  });
}
