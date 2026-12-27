import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/modeles.dart';
import 'package:stepup_mobile/design/composants.dart';
import 'package:stepup_mobile/features/campagnes/campagnes_gestion.dart';
import 'package:stepup_mobile/features/coordination/activites_gestion.dart';
import 'package:stepup_mobile/features/notifications/notifications.dart';
import 'package:stepup_mobile/features/scanner/scanner.dart';

import 'coordination_test.dart' hide main;
import 'vie_etudiante_test.dart' hide main;

Json paiement(int n, String nom, {String moyen = 'virement', String statut = 'pending', String? entre}) => {
      'id': n, 'reference': 'STP-000$n', 'amount': '5000.00', 'currency': 'CDF', 'method': moyen, 'method_label': moyen == 'virement' ? 'Virement bancaire' : 'Mobile Money', 'operator_label': moyen == 'virement' ? '' : 'Orange Money', 'phone': '', 'status': statut, 'note': '',
      'created_at': iso(-1), 'confirmed_at': statut == 'confirmed' ? iso(0) : null, 'user': {'id': n, 'name': nom, 'email': 'e$n@exemple.test', 'university': 'UPC', 'promotion': 'l1'}, 'ticket': statut == 'confirmed' ? {'code': 'K-AAAA-000$n', 'valid': true, 'scanned_at': entre} : null,
    };
Json geree({int id = 7, String code = 'ACT7', String titre = 'Formation Excel', String nature = 'formation', bool gratuite = false, String etat = 'open', List<Json> paiements = const [], int entres = 0, List<Json> accueil = const [], int jours = 5, Json? diffusion}) => {
      'id': id, 'code': code, 'title': titre, 'description': 'Trois séances.', 'starts_at': iso(jours), 'ends_at': null, 'place': 'Salle 12', 'price': gratuite ? '0.00' : '5000.00', 'currency': 'CDF', 'state': etat, 'capacity': 40, 'remaining': 38, 'free': gratuite, 'poster': false, 'photos': [],
      'participants': paiements.where((p) => p['status'] == 'confirmed').length, 'kind': nature, 'kind_label': 'Formation', 'academic': nature != 'evenement', 'hours': 12.0, 'modules': ['Formules'], 'diffusion': diffusion ?? {'actualites': true, 'publique': false, 'universites': [], 'auditoires': []}, 'reminder_hours': 48, 'last_reminder_at': null,
      'paid': paiements.where((p) => p['status'] == 'confirmed').length, 'pending': paiements.where((p) => p['status'] == 'pending').length, 'collected': '5000.00', 'entered': entres, 'scanners': accueil, 'cv_closed_at': null, 'cv_proposed': 0, 'cv_accepted': 0, 'payments': paiements,
    };
Json campagne(int id, {String nom = 'Rentrée 2027', int inscrits = 3, bool active = true}) => {'id': id, 'name': nom, 'description': '', 'code': 'CAMP$id', 'active': active, 'audience': 'etudiant', 'starts_at': null, 'ends_at': iso(3), 'max_signups': null, 'created_at': iso(-1), 'state': active ? 'open' : 'paused', 'signups': inscrits, 'new_accounts': 2, 'by_university': [{'university': 'UPC', 'n': 2}], 'people': [{'name': 'Paul Tshala', 'email': 'p@exemple.test', 'university': 'UPC', 'filiere': 'Droit', 'new_account': true, 'at': iso(0)}]};

class ServeurActivites extends ServeurCoord {
  ServeurActivites({super.taches, super.role, List<Json>? activites}) {
    poser(activites ?? [geree()]);
    reponses['/campagnes/admin/'] = {'campaigns': [campagne(1)]};
    reponses['/campagnes/admin/1/'] = campagne(1);
    reponses['/paiements/scan/'] = {'activities': [{'id': 7, 'code': 'ACT7', 'title': 'Formation Excel', 'starts_at': iso(0), 'place': 'Salle 12', 'paid': 40, 'entered': 11}]};
  }
  void poser(List<Json> l) {
    reponses['/paiements/admin/'] = {'activities': l, 'test_mode': false, 'auditoires': [{'id': 4, 'name': 'L1 Économie', 'university': 'UPC'}], 'reminder_choices': [0, 24, 48, 72]};
    for (final a in l) {
      reponses['/paiements/admin/${a['id']}/'] = a;
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(preparer);
  setUp(() => coffre = CoffreMemoire('jeton'));

  group('données', () {
    test('seul ce qui change est envoyé', () {
      expect(differences({'a': 1, 'b': [1, 2], 'c': null}, {'a': 1, 'b': [1, 3], 'c': null}), {'b': [1, 3]});
    });
    test('liens, droits et adresses', () {
      expect(adresseDe('#/scan'), R.scanner);
      expect(adresseDe('#/coord/activites'), R.activitesGestion);
      const e = Utilisateur(id: 1, role: 'etudiant');
      expect(accessible(e, R.scanner), isTrue);
      expect(accessible(e, R.activitesGestion), isFalse);
      expect(accessible(e, R.campagnes), isFalse);
    });
    test('activités à contrôler : celle du jour, les prochaines, sans date, puis les passées', () {
      final n = DateTime(2027, 1, 10, 9);
      Entree e(int id, DateTime? d) => Entree({'id': id, 'starts_at': d?.toUtc().toIso8601String()});
      expect(parProximite([e(1, DateTime(2027, 1, 3)), e(2, null), e(3, DateTime(2027, 1, 20)), e(4, DateTime(2027, 1, 10, 8)), e(5, DateTime(2027, 1, 8))], n).map((x) => x.id), [4, 3, 2, 5, 1]);
    });
    test('un code relu aussitôt est ignoré, tant qu’il reste devant l’appareil', () {
      final f = Filtre(), t = DateTime(2027);
      expect(f.prendre('A', t), isTrue);
      expect(f.prendre('A', t.add(const Duration(seconds: 3))), isFalse);
      f.prolonger('A', t.add(const Duration(seconds: 6)));
      f.prolonger('B', t.add(const Duration(seconds: 6)));
      expect(f.prendre('A', t.add(const Duration(seconds: 9))), isFalse);
      expect(f.prendre('B', t.add(const Duration(seconds: 9))), isTrue);
      expect(f.prendre('A', t.add(const Duration(seconds: 10))), isTrue);
      expect(f.prendre('A', t.add(const Duration(seconds: 15))), isTrue);
    });
    test('affiche PDF', () async {
      final o = await affichePdf(Campagne(campagne(1)));
      expect(latin1.decode(o.take(5).toList()), '%PDF-');
    });
  });

  testWidgets('onglets et rangées selon les droits', (t) async {
    await ouvrir(t, ServeurActivites(taches: ['coord.insc.view']), R.accueil);
    expect(vu('Scanner'), findsNothing);
    await toucher(t, 'Plus');
    expect(vu('Activités et formations'), findsNothing);
    expect(vu('Campagnes d’inscription'), findsNothing);
  });

  testWidgets('virement : confirmer, réponse perdue mais enregistrée', (t) async {
    final s = ServeurActivites(activites: [geree(paiements: [paiement(1, 'Paul Tshala'), paiement(2, 'Ruth Mbala', moyen: 'mobile_money')])])..perdus.add('POST /paiements/admin/payments/1/confirm/');
    s.envois['POST /paiements/admin/payments/1/confirm/'] = (_) {
      s.poser([geree(paiements: [paiement(1, 'Paul Tshala', statut: 'confirmed'), paiement(2, 'Ruth Mbala', moyen: 'mobile_money')])]);
      return {};
    };
    await ouvrir(t, s, R.activitesGestion);
    await toucher(t, 'Formation Excel');
    await toucher(t, 'Inscrits (0)');
    await toucher(t, 'Virements à confirmer (1)');
    expect(vu('Ruth Mbala'), findsNothing);
    await toucher(t, 'Paul Tshala');
    await saisir(t, 'Référence bancaire', 'OP-55');
    await toucher(t, 'Confirmer le virement');
    await toucher(t, 'Confirmer le virement');
    expect(s.corps['POST /paiements/admin/payments/1/confirm/'], {'note': 'OP-55'});
    expect(contient('Virement confirmé'), findsWidgets);
    expect(vu('K-AAAA-0001'), findsOneWidget);
    expect(vu('Annuler la participation'), findsOneWidget);
    await passer(t);
  });

  testWidgets('paiement mobile en attente : rien à confirmer à la main', (t) async {
    await ouvrir(t, ServeurActivites(activites: [geree(paiements: [paiement(2, 'Ruth Mbala', moyen: 'mobile_money')])]), R.activiteGeree('ACT7'));
    await toucher(t, 'Inscrits (0)');
    await toucher(t, 'Ruth Mbala');
    expect(vu('Confirmer le virement'), findsNothing);
  });

  testWidgets('annulation d’une participation : motif envoyé, gardé après une panne', (t) async {
    final s = ServeurActivites(activites: [geree(paiements: [paiement(1, 'Paul Tshala', statut: 'confirmed')])])..envois['POST /paiements/admin/payments/1/refund/'] = (_) => (503, 'Indisponible.');
    await ouvrir(t, s, R.activiteGeree('ACT7'));
    await toucher(t, 'Inscrits (1)');
    await toucher(t, 'Paul Tshala');
    await toucher(t, 'Annuler la participation');
    await toucher(t, 'Paiement reçu en double.');
    await toucher(t, 'Annuler la participation');
    expect(s.corps['POST /paiements/admin/payments/1/refund/'], {'note': 'Paiement reçu en double.'});
    await toucher(t, 'Annuler la participation');
    expect(find.widgetWithText(TextField, 'Paiement reçu en double.'), findsOneWidget);
  });

  testWidgets('création : champs vérifiés, annonce confirmée, réponse perdue retrouvée', (t) async {
    final s = ServeurActivites(activites: [geree()])..perdus.add('POST /paiements/admin/');
    s.envois['POST /paiements/admin/'] = (c) {
      s.poser([geree(), geree(id: 8, code: 'ACT8', titre: c['title'] as String, nature: 'evenement', gratuite: true)..['place'] = c['place']]);
      return {};
    };
    await ouvrir(t, s, R.activitesGestion);
    await toucher(t, 'Nouvelle activité');
    await toucher(t, 'Payante');
    await toucher(t, 'Créer l’activité');
    expect(vu('Donnez un titre à l’activité.'), findsOneWidget);
    expect(contient('Indiquez le montant'), findsOneWidget);
    expect(s.corps, isEmpty);
    await toucher(t, 'Gratuite');
    await saisir(t, 'Titre', 'Forum des métiers');
    await saisir(t, 'Lieu', 'Gombe');
    await toucher(t, 'Actualités · tous les étudiants');
    await toucher(t, 'Créer l’activité');
    expect(s.corps, isEmpty);
    await toucher(t, 'Créer et annoncer');
    final c = s.corps['POST /paiements/admin/']!;
    expect((c['title'], c['price'], c['kind'], c['capacity'], c['reminder_hours']), ('Forum des métiers', '0', 'evenement', null, 48));
    expect(c['diffusion'], {'actualites': true, 'publique': false, 'universites': [], 'auditoires': []});
    expect(s.journal.where((x) => x == 'POST /paiements/admin/').length, 1);
    // La fiche de la nouvelle activité s'ouvre.
    expect(vu('Forum des métiers'), findsWidgets);
    expect(vu('Lien et QR code'), findsOneWidget);
    await passer(t);
  });

  testWidgets('modification : montant figé après un paiement, seul le champ changé part', (t) async {
    final s = ServeurActivites(activites: [geree(paiements: [paiement(1, 'Paul Tshala', statut: 'confirmed')])]);
    await ouvrir(t, s, R.activiteGeree('ACT7'));
    await toucher(t, 'Modifier');
    expect(contient('ne peut plus changer'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is Champ && w.libelle == 'Montant'), findsNothing);
    await saisir(t, 'Lieu', 'Salle 14');
    await toucher(t, 'Enregistrer');
    expect(s.corps['PATCH /paiements/admin/7/'], {'place': 'Salle 14'});
    await passer(t);
  });

  testWidgets('accueil : ajouter une personne ; clôture impossible sans entrée', (t) async {
    final s = ServeurActivites();
    s.envois['POST /paiements/admin/7/scanners/'] = (c) {
      s.poser([geree(accueil: [{'id': 3, 'name': 'Jonas Kabeya', 'email': c['email']}])]);
      return {};
    };
    await ouvrir(t, s, R.activiteGeree('ACT7'));
    await toucher(t, 'Clôturer la formation');
    expect(vu('Clôturer la formation ?'), findsNothing);
    await saisir(t, 'Ajouter une personne', 'jonas@exemple.test');
    await toucher(t, 'Donner l’accès au scanner');
    expect(s.corps['POST /paiements/admin/7/scanners/'], {'email': 'jonas@exemple.test'});
    expect(vu('jonas@exemple.test'), findsOneWidget);
    await passer(t);
  });

  testWidgets('droit de consultation seul : aucune modification proposée', (t) async {
    await ouvrir(t, ServeurActivites(taches: ['coord.pay.view'], activites: [geree(paiements: [paiement(1, 'Paul Tshala')])]), R.activiteGeree('ACT7'));
    for (final x in ['Modifier', 'Fermer les inscriptions', 'Annuler l’activité', 'Scanner les entrées', 'Ajouter une photo']) {
      expect(vu(x), findsNothing, reason: x);
    }
    await toucher(t, 'Inscrits (0)');
    await toucher(t, 'Paul Tshala');
    expect(vu('Confirmer le virement'), findsNothing);
  });

  testWidgets('scanner : acceptée, déjà entrée après une réponse perdue, refusée', (t) async {
    final s = ServeurActivites();
    var n = 0;
    s.envois['POST /paiements/scan/'] = (c) => switch (c['code']) {
          'K-AAAA-0001' => {'result': 'ok', 'reason': '', 'name': 'Paul Tshala', 'university': 'UPC', 'promotion': 'l1', 'at': iso(0), 'entered': 12, 'paid': 40},
          'K-AAAA-0002' => n++ == 0 ? {'result': 'ok'} : {'result': 'already', 'reason': 'Déjà entré.', 'name': 'Ruth Mbala', 'at': iso(0), 'entered': 13, 'paid': 40},
          _ => {'result': 'refused', 'reason': 'Ce code est pour une autre activité : « Gala ».', 'entered': 13, 'paid': 40},
        };
    await ouvrir(t, s, R.scanner);
    await toucher(t, 'Formation Excel');
    expect(vu('11 / 40'), findsOneWidget);
    Future<void> code(String x) async {
      await toucher(t, 'Saisir le code à la main');
      await saisir(t, 'Code du billet ou matricule', x);
      await toucher(t, 'Vérifier');
    }

    await code('k-aaaa-0001');
    expect(s.corps['POST /paiements/scan/'], {'activity': 7, 'code': 'K-AAAA-0001'});
    expect(vu('Entrée acceptée'), findsOneWidget);
    expect(vu('Paul Tshala'), findsOneWidget);
    // L'écran revient seul à l'appareil photo.
    await t.pump(const Duration(seconds: 3));
    await attendre(t);
    expect(vu('Entrée acceptée'), findsNothing);
    expect(vu('12 / 40'), findsOneWidget);

    s.perdus.add('POST /paiements/scan/');
    await code('K-AAAA-0002');
    expect(contient('Pas de réponse du serveur'), findsOneWidget);
    s.perdus.clear();
    await code('K-AAAA-0002');
    expect(vu('Déjà entré'), findsOneWidget);
    expect(contient('votre essai précédent'), findsOneWidget);
    await toucher(t, 'Touchez l’écran pour continuer');
    await code('K-ZZZZ-0009');
    expect(vu('Entrée refusée'), findsOneWidget);
    expect(vu('Ce code est pour une autre activité : « Gala ».'), findsOneWidget);
  });

  testWidgets('étudiant chargé de l’accueil : rangée d’accueil et scanner', (t) async {
    final s = Serveur()..reponses['/paiements/scan/'] = {'activities': [{'id': 7, 'title': 'Formation Excel', 'starts_at': iso(0), 'place': '', 'paid': 4, 'entered': 0}]};
    await ouvrir(t, s, R.accueil);
    await toucher(t, 'Scanner les entrées');
    expect(contient('0 entrés sur 4'), findsOneWidget);
  });

  testWidgets('campagnes : réservées à l’administrateur', (t) async {
    await ouvrir(t, ServeurActivites(), R.campagnes);
    expect(vu('Réservé à l’administrateur'), findsOneWidget);
  });

  testWidgets('campagne : créer, présenter avec compteur en direct, mettre en pause', (t) async {
    final s = ServeurActivites(role: 'superadmin');
    s.envois['POST /campagnes/admin/'] = (c) {
      s.reponses['/campagnes/admin/'] = {'campaigns': [campagne(1), campagne(2, nom: 'Salle B', inscrits: 0)]};
      return s.reponses['/campagnes/admin/2/'] = campagne(2, nom: 'Salle B', inscrits: 0);
    };
    await ouvrir(t, s, R.campagnes);
    await toucher(t, 'Nouvelle campagne');
    await toucher(t, 'Créer la campagne');
    expect(vu('Donnez un nom à la campagne.'), findsOneWidget);
    await saisir(t, 'Nom de la campagne', 'Salle B');
    await toucher(t, 'Créer la campagne');
    expect(s.corps['POST /campagnes/admin/'], {'name': 'Salle B', 'description': '', 'audience': 'etudiant', 'starts_at': null, 'ends_at': null, 'max_signups': null});
    await toucher(t, 'Présenter le QR code');
    expect(vu('inscrits'), findsOneWidget);
    s.reponses['/campagnes/admin/'] = {'campaigns': [campagne(2, nom: 'Salle B', inscrits: 17)]};
    await t.pump(const Duration(seconds: 5));
    await attendre(t);
    expect(vu('17'), findsOneWidget);
    // Panne : le dernier compte reste affiché, avec son heure.
    s.reponses.remove('/campagnes/admin/');
    await t.pump(const Duration(seconds: 5));
    await attendre(t);
    expect(vu('17'), findsOneWidget);
    expect(contient('Sans connexion'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Fermer'));
    await attendre(t);
    await toucher(t, 'Mettre en pause');
    await toucher(t, 'Mettre en pause');
    expect(s.corps['PATCH /campagnes/admin/2/'], {'active': false});
    await passer(t);
  });

  testWidgets('création perdue puis réseau coupé : le second essai retrouve l’activité sans la recréer', (t) async {
    final s = ServeurActivites(activites: [geree()])..perdus.add('POST /paiements/admin/');
    s.envois['POST /paiements/admin/'] = (c) {
      final l = [geree(), geree(id: 8, code: 'ACT8', titre: c['title'] as String, gratuite: true)..['place'] = ''];
      s.poser(l);
      final liste = s.reponses.remove('/paiements/admin/');
      s.reponses['liste'] = liste;
      return {};
    };
    await ouvrir(t, s, R.activitesGestion);
    await toucher(t, 'Nouvelle activité');
    await saisir(t, 'Titre', 'Gala');
    await toucher(t, 'Créer l’activité');
    expect(contient('Serveur injoignable'), findsWidgets);
    s.reponses['/paiements/admin/'] = s.reponses['liste'];
    await toucher(t, 'Créer l’activité');
    expect(s.journal.where((x) => x == 'POST /paiements/admin/').length, 1);
    expect(vu('Lien et QR code'), findsOneWidget);
    await passer(t);
  });

  testWidgets('billet déjà servi il y a longtemps : jamais présenté comme notre propre essai', (t) async {
    final s = ServeurActivites()..perdus.add('POST /paiements/scan/');
    s.envois['POST /paiements/scan/'] = (_) => {'result': 'already', 'reason': 'Déjà entré.', 'name': 'Ruth Mbala', 'at': DateTime.now().toUtc().subtract(const Duration(hours: 1)).toIso8601String()};
    await ouvrir(t, s, R.scanner);
    await toucher(t, 'Formation Excel');
    for (var i = 0; i < 2; i++) {
      await toucher(t, 'Saisir le code à la main');
      await saisir(t, 'Code du billet ou matricule', 'K-AAAA-0002');
      await toucher(t, 'Vérifier');
      s.perdus.clear();
    }
    expect(contient('Ce billet a déjà servi'), findsOneWidget);
    expect(contient('votre essai précédent'), findsNothing);
  });
}
