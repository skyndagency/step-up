import 'package:flutter_test/flutter_test.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/modeles.dart';
import 'package:stepup_mobile/design/composants.dart';
import 'package:stepup_mobile/features/coordination/elections_gestion.dart';
import 'package:stepup_mobile/features/elections/elections.dart';
import 'package:stepup_mobile/features/notifications/notifications.dart';

import 'coordination_test.dart' hide main;
import 'vie_etudiante_test.dart' hide main;

Json info(int id, String titre, {bool brouillon = false, bool une = false, String categorie = 'officielle', Json? sondage}) => {
      'id': 'sn-$id', 'srv': id, 'title': titre, 'category': categorie, 'excerpt': 'Un résumé.', 'body': 'Un texte assez long pour être accepté par le serveur.', 'is_featured': une, 'status': brouillon ? 'brouillon' : 'publie',
      'cover_file_id': null, 'event': null, 'published_at': brouillon ? null : iso(-id), 'viewed': true, 'views': 12, 'social': {'likes': 2, 'liked': false, 'comments': 0, 'shares': {'total': 3}}, 'poll': sondage,
    };
Json avis(int id, String titre, {bool epingle = false}) => {'id': 'sv-$id', 'srv': id, 'category': 'public', 'title': titre, 'description': '', 'pinned': epingle, 'published_at': iso(-id), 'file': {'name': 'a.pdf', 'kind': 'pdf', 'size': 3000}, 'publisher': 'Coordination STEP-Up', 'can_manage': true, 'downloads': 5, 'seen': true};
Json dossier(int id, String nom, String statut, {String note = ''}) => {'id': id, 'name': nom, 'email': 'c$id@exemple.test', 'university': 'UPC', 'promotion': 'l1', 'slogan': 'Ensemble', 'programme': 'Servir les étudiants.', 'youtube_id': '', 'photo': false, 'status': statut, 'note': note, 'correct_until': iso(2), 'can_edit': statut == 'rejected', 'post': 10};
Json geree({String phase = 'candidatures', List<Json>? dossiers, List<Json> votants = const [], List<Json> observateurs = const []}) => {
      ...election(phase: phase), 'scope': 'tous', 'scope_value': '', 'access_code': 'ELX-AB12', 'enrol_price': '0.00',
      'posts': [{'id': 10, 'title': 'Président(e)', 'seats': 1, 'allow_blank': true, 'conditions': 'Être inscrit', 'candidates': dossiers ?? [dossier(1, 'Aline Mukendi', 'approved'), dossier(2, 'Jonas Kabeya', 'pending')]}],
      'stats': {'eligible': 40, 'accesses': 20, 'voters': 10, 'voted': 5, 'ballots': 5, 'pending': dossiers == null ? 1 : 0}, 'codes': {'total': 3, 'used': 1}, 'chain': {'valid': true, 'broken_at': null}, 'observers': observateurs, 'voters': votants,
      'results': phase == 'resultats' ? [{'title': 'Président(e)', 'seats': 1, 'blank': 0, 'tie': false, 'candidates': [{'name': 'Aline Mukendi', 'votes': 5, 'share': 100.0, 'elected': true}]}] : null,
    };
Json auditoires({String annee = '2026-2027', bool candidature = true, String? chef = 'ETU-26-1111111-A'}) => {
      'year': annee, 'candidatures': [if (candidature) {'id': 5, 'name': 'Ruth Mbala', 'matricule': 'ETU-26-3333333-C', 'email': 'r@exemple.test', 'motivation': 'Je veux aider ma promotion.', 'promotion': 'L1 Droit · UPC', 'created_at': iso(-1)}],
      'auditoires': [{'id': 4, 'name': 'L1 Économie', 'university': 'UPC', 'chef': chef == null ? null : {'name': 'Aline Mukendi', 'matricule': chef}, 'members': 12, 'pending': 2, 'adjoints': ['Paul Tshala']}],
      'late_requests': [{'id': 1, 'student': 'Marc Ilunga', 'auditoire': 'L1 Économie', 'chef': 'Aline Mukendi', 'created_at': iso(-20)}], 'closure': {'auditoires': 1, 'members': 12, 'communiques': 7}, 'history': [],
    };

class ServeurPublication extends ServeurCoord {
  ServeurPublication({super.taches, super.role}) {
    infos([info(1, 'Rentrée académique'), info(2, 'Résultats du jury', une: true)]);
    lesAvis([avis(1, 'Calendrier des stages')]);
    elire(geree());
    reponses['/elections/3/urne/'] = {'election': 3, 'genesis': 'g', 'closed': false, 'total': 0, 'valid': true, 'broken_at': null, 'ballots': []};
    codes(['ENR-AAAA-1111']);
    reponses['/auditoires/admin/'] = auditoires();
  }
  void infos(List<Json> l) => reponses['/news/sync/'] = {'news': l, 'can_publish': true};
  void lesAvis(List<Json> l) => reponses['/valve/sync/'] = {'notices': l, 'can_publish': {'public': true}};
  void elire(Json e, {bool liste = true}) {
    reponses['/elections/admin/'] = {'elections': [if (liste) e], 'scopes': {}, 'auditoires': [{'id': 4, 'name': 'L1 Économie', 'university': 'UPC'}]};
    reponses['/elections/admin/3/'] = e;
  }
  void codes(List<String> l) => reponses['/elections/admin/3/codes/'] = {'codes': [for (final (i, c) in l.indexed) {'code': c, 'used': i == 0, 'used_at': null}]};
  int nombre_(String cle) => journal.where((x) => x == cle).length;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(preparer);
  setUp(() => coffre = CoffreMemoire('jeton'));
  const texteLong = 'La rentrée a lieu lundi à huit heures dans tous les campus.';

  test('liens et accès', () {
    expect(adresseDe('#/coord/elections?id=3'), R.electionGeree('3'));
    expect(adresseDe('#/coord/elections'), R.electionsGestion);
    expect(adresseDe('#/coord/auditoires'), R.auditoiresGestion);
    expect(accessible(const Utilisateur(id: 1, role: 'etudiant'), R.electionGeree('3')), isFalse);
  });

  group('actualités', () {
    testWidgets('publier : confirmation, puis un seul envoi même après une coupure', (t) async {
      final s = ServeurPublication();
      s.envois['POST /news/'] = (c) {
        s.infos([info(9, '${c['title']}'), info(1, 'Rentrée académique')]);
        return null;
      };
      s.perdus.add('POST /news/');
      await ouvrir(t, s, R.actualites);
      await toucher(t, 'Écrire une actualité');
      await toucher(t, 'Publier');
      expect(vu('Corrigez les champs signalés.'), findsOneWidget);
      await toucher(t, 'Choisir');
      await toucher(t, 'Annonces officielles');
      await saisir(t, 'Titre', 'Rentrée du lundi');
      await saisir(t, 'Texte', texteLong);
      await toucher(t, 'Publier');
      expect(vu('Publier maintenant ?'), findsOneWidget);
      expect(s.journal, isNot(contains('POST /news/')));
      await toucher(t, 'Publier');
      expect(s.nombre_('POST /news/'), 1);
      expect(s.corps['POST /news/'], containsPair('status', 'publie'));
      expect(vu('Nouvelle actualité'), findsNothing);
      await approcher(t, find.text('Rentrée du lundi'));
      expect(vu('Rentrée du lundi'), findsOneWidget);
      await passer(t);
    });
    testWidgets('coupure totale : l’essai suivant modifie l’actualité retrouvée, sans doublon', (t) async {
      final s = ServeurPublication();
      s.envois['POST /news/'] = (c) {
        s.reponses.remove('/news/sync/'); // plus aucune réponse
        return null;
      };
      s.perdus.add('POST /news/');
      await ouvrir(t, s, R.actualites);
      await toucher(t, 'Écrire une actualité');
      await toucher(t, 'Choisir');
      await toucher(t, 'Annonces officielles');
      await saisir(t, 'Titre', 'Rentrée du lundi');
      await saisir(t, 'Texte', texteLong);
      await toucher(t, 'Enregistrer en brouillon');
      expect(vu('Nouvelle actualité'), findsOneWidget);
      s.infos([info(9, 'Rentrée du lundi', brouillon: true)]);
      s.perdus.clear();
      s.envois.remove('POST /news/');
      await toucher(t, 'Enregistrer en brouillon');
      expect(s.corps['POST /news/'], containsPair('id', '9'));
      expect(vu('Nouvelle actualité'), findsNothing);
      await passer(t);
    });
    testWidgets('sans la tâche de publier : brouillons seulement, une actualité publiée ne se modifie pas', (t) async {
      final s = ServeurPublication(taches: ['coord.news.write']);
      await ouvrir(t, s, R.actualite('1'));
      expect(vu('Modifier'), findsNothing);
      expect(vu('Supprimer'), findsNothing);
      await ouvrir(t, s, R.actualites);
      await toucher(t, 'Écrire une actualité');
      expect(vu('Publier'), findsNothing);
      expect(vu('Enregistrer en brouillon'), findsOneWidget);
      expect(vu('Mettre à la une'), findsNothing);
    });
    testWidgets('l’administrateur lit, sans écrire (même règle que le serveur)', (t) async {
      await ouvrir(t, ServeurPublication(role: 'superadmin'), R.actualites);
      expect(vu('Écrire une actualité'), findsNothing);
    });
    testWidgets('à la une : rien n’est envoyé si un collègue l’a déjà fait', (t) async {
      final s = ServeurPublication();
      await ouvrir(t, s, R.actualite('1'));
      s.infos([info(1, 'Rentrée académique', une: true)]);
      await toucher(t, 'Mettre à la une');
      expect(s.journal, isNot(contains('POST /news/1/')));
      expect(vu('Retirer de la une'), findsOneWidget);
      await passer(t);
    });
    testWidgets('sondage : deux réponses au moins ; réponses figées après un vote', (t) async {
      final s = ServeurPublication();
      s.infos([info(6, 'Quel horaire préférez-vous ?', categorie: 'sondage', sondage: {'multiple': false, 'closes_at': null, 'closed': false, 'voters': 4, 'voted': [], 'show': true, 'options': [{'id': 1, 'label': 'Matin', 'pct': 50}, {'id': 2, 'label': 'Soir', 'pct': 50}]})]);
      await ouvrir(t, s, R.actualite('6'));
      await toucher(t, 'Modifier');
      expect(contient('les réponses du sondage ne peuvent plus changer'), findsOneWidget);
      expect(vu('Ajouter une réponse'), findsNothing);
      await toucher(t, 'Enregistrer');
      expect(s.corps['POST /news/']!['options'], '["Matin","Soir"]');
      await passer(t);
    });
    testWidgets('supprimer : confirmation, puis retour à la liste', (t) async {
      final s = ServeurPublication();
      s.envois['DELETE /news/1/'] = (_) {
        s.infos([info(2, 'Résultats du jury')]);
        return null;
      };
      s.perdus.add('DELETE /news/1/');
      await ouvrir(t, s, R.actualites);
      await toucher(t, 'Rentrée académique');
      await toucher(t, 'Supprimer');
      await toucher(t, 'Supprimer');
      expect(vu('Actualité supprimée.'), findsWidgets);
      await remonter(t);
      expect(vu('Écrire une actualité'), findsOneWidget);
      await passer(t);
    });
  });

  group('e-Valve', () {
    testWidgets('épingler puis retirer un avis', (t) async {
      final s = ServeurPublication();
      s.envois['POST /valve/1/'] = (_) {
        s.lesAvis([avis(1, 'Calendrier des stages', epingle: true)]);
        return null;
      };
      s.envois['DELETE /valve/1/'] = (_) {
        s.lesAvis([]);
        return null;
      };
      await ouvrir(t, s, R.valve);
      await toucher(t, 'Épingler en tête');
      expect(s.corps['POST /valve/1/'], {'action': 'pin', 'value': true});
      expect(vu('Désépingler'), findsOneWidget);
      await passer(t);
      await toucher(t, 'Retirer');
      await toucher(t, 'Retirer');
      expect(vu('Avis retiré.'), findsWidgets);
      expect(vu('Aucun avis pour le moment'), findsOneWidget);
      await passer(t);
    });
    testWidgets('un avis sans document ne part pas', (t) async {
      final s = ServeurPublication();
      await ouvrir(t, s, R.valve);
      await toucher(t, 'Publier un avis');
      await saisir(t, 'Titre', 'Horaires');
      await toucher(t, 'Publier');
      expect(vu('Choisissez un fichier PDF ou une image.'), findsOneWidget);
      expect(s.journal, isNot(contains('POST /valve/')));
    });
  });

  group('élections', () {
    testWidgets('créer : proposée avec un calendrier, une seule création malgré la coupure', (t) async {
      final s = ServeurPublication()..elire(geree(), liste: false);
      s.envois['POST /elections/admin/'] = (c) {
        s.elire({...geree(phase: 'preparation', dossiers: []), 'title': c['title'], 'vote_start': c['vote_start']});
        return null;
      };
      s.perdus.add('POST /elections/admin/');
      await ouvrir(t, s, R.electionsGestion);
      await toucher(t, 'Nouvelle élection');
      await toucher(t, 'Créer l’élection');
      expect(vu('Donnez un titre à l’élection.'), findsOneWidget);
      await saisir(t, 'Titre', 'Délégués 2027');
      await toucher(t, 'Créer l’élection');
      expect(s.nombre_('POST /elections/admin/'), 1);
      final c = s.corps['POST /elections/admin/']!;
      expect((c['posts'] as List).map((p) => p['seats']), [1, 3]);
      expect(DateTime.parse('${c['cand_end']}').isBefore(DateTime.parse('${c['vote_start']}')), isTrue);
      expect(vu('ELX-AB12'), findsOneWidget); // la fiche s'ouvre
      await passer(t);
    });
    testWidgets('création perdue puis corrigée : pas de doublon, et la première version est annoncée', (t) async {
      final s = ServeurPublication()..elire(geree(), liste: false);
      s.envois['POST /elections/admin/'] = (_) {
        s.reponses.remove('/elections/admin/');
        return null;
      };
      s.perdus.add('POST /elections/admin/');
      await ouvrir(t, s, R.electionsGestion);
      await toucher(t, 'Nouvelle élection');
      await saisir(t, 'Titre', 'Délégués 2027');
      await toucher(t, 'Créer l’élection');
      expect(contient('L’envoi est peut-être passé'), findsOneWidget);
      final c = s.corps['POST /elections/admin/']!;
      s.elire({...geree(phase: 'preparation', dossiers: []), 'title': c['title'], 'vote_start': c['vote_start']});
      await saisir(t, 'Titre', 'Délégués de 2027');
      await toucher(t, 'Créer l’élection');
      expect(s.nombre_('POST /elections/admin/'), 1);
      expect(contient('L’élection était déjà créée'), findsWidgets);
      expect(vu('ELX-AB12'), findsOneWidget);
      await passer(t);
    });
    testWidgets('poste perdu puis renommé : pas de second poste', (t) async {
      final s = ServeurPublication();
      s.envois['POST /elections/admin/3/postes/'] = (_) {
        s.reponses.remove('/elections/admin/3/');
        return null;
      };
      s.perdus.add('POST /elections/admin/3/postes/');
      await ouvrir(t, s, R.electionGeree('3'));
      await toucher(t, 'Aperçu');
      await toucher(t, 'Ajouter un poste');
      await saisir(t, 'Nom du poste', 'Trésorier');
      await toucher(t, 'Ajouter le poste');
      final e = geree();
      (e['posts'] as List).add({'id': 11, 'title': 'Trésorier', 'seats': 1, 'allow_blank': true, 'conditions': '', 'candidates': <Json>[]});
      s.elire(e);
      await saisir(t, 'Nom du poste', 'Trésorière');
      await toucher(t, 'Ajouter le poste');
      expect(s.nombre_('POST /elections/admin/3/postes/'), 1);
      expect(contient('Le poste était déjà ajouté'), findsWidgets);
      await passer(t);
    });
    testWidgets('modifier pendant le vote : seuls les champs permis, et seulement ce qui change', (t) async {
      final s = ServeurPublication()..elire(geree(phase: 'vote'));
      await ouvrir(t, s, R.electionGeree('3'));
      await toucher(t, 'Modifier l’élection');
      expect(vu('Ouverture du vote'), findsOneWidget); // sur la fiche, derrière : pas dans le formulaire
      expect(vu('Prix du code d’enrôlement'), findsNothing);
      await saisir(t, 'Titre', 'Bureau 2027');
      await toucher(t, 'Enregistrer');
      expect(s.corps['PATCH /elections/admin/3/'], {'title': 'Bureau 2027'});
      await passer(t);
    });
    testWidgets('candidature : la liste s’ouvre sur ce qui attend ; valider malgré une réponse perdue', (t) async {
      final s = ServeurPublication();
      s.envois['POST /elections/admin/3/candidats/2/'] = (_) {
        s.elire(geree(dossiers: [dossier(1, 'Aline Mukendi', 'approved'), dossier(2, 'Jonas Kabeya', 'approved')]));
        return null;
      };
      s.perdus.add('POST /elections/admin/3/candidats/2/');
      await ouvrir(t, s, R.electionGeree('3'));
      await toucher(t, 'Jonas Kabeya');
      expect(contient('Être inscrit'), findsOneWidget);
      await toucher(t, 'Valider');
      await toucher(t, 'Valider');
      expect(vu('Candidature validée.'), findsWidgets);
      await passer(t);
    });
    testWidgets('refuser demande un motif', (t) async {
      final s = ServeurPublication();
      await ouvrir(t, s, R.electionGeree('3'));
      await toucher(t, 'Jonas Kabeya');
      await toucher(t, 'Refuser');
      await toucher(t, 'Programme trop court ou incomplet.');
      await toucher(t, 'Refuser et prévenir');
      expect(s.corps['POST /elections/admin/3/candidats/2/'], {'action': 'reject', 'note': 'Programme trop court ou incomplet.'});
      await passer(t);
    });
    testWidgets('clôturer le vote : confirmation, puis résultats', (t) async {
      final s = ServeurPublication()..elire(geree(phase: 'vote'));
      s.envois['PATCH /elections/admin/3/'] = (_) {
        s.elire(geree(phase: 'resultats'));
        return null;
      };
      await ouvrir(t, s, R.electionGeree('3'));
      expect(vu('Ajouter un poste'), findsNothing);
      await toucher(t, 'Clôturer le vote');
      expect(s.journal, isNot(contains('PATCH /elections/admin/3/')));
      await toucher(t, 'Clôturer et publier');
      expect(s.corps['PATCH /elections/admin/3/'], {'action': 'cloturer'});
      expect(contient('élu(e)'), findsOneWidget);
      expect(vu('Clôturer le vote'), findsNothing);
      await passer(t);
    });
    testWidgets('codes, émargement et observateurs', (t) async {
      final s = ServeurPublication()..elire(geree(phase: 'vote', votants: [{'id': 1, 'name': 'Grâce Mbuyi', 'email': 'g@exemple.test', 'via': "Code d'enrôlement", 'voted': true, 'enrolled_at': iso(-1)}, {'id': 2, 'name': 'Paul Tshala', 'email': 'p@exemple.test', 'via': 'Paiement en ligne', 'voted': false, 'enrolled_at': iso(-1)}]))..codes(['ENR-AAAA-1111', 'ENR-BBBB-2222']);
      await ouvrir(t, s, R.electionGeree('3'));
      await toucher(t, 'Codes');
      expect(vu('Imprimer les 1 codes libres'), findsOneWidget);
      await saisir(t, 'Nombre de codes', '900');
      await toucher(t, 'Générer et imprimer');
      expect(s.journal, isNot(contains('POST /elections/admin/3/codes/')));
      await passer(t);
      await toucher(t, 'Émargement');
      expect(vu('Nouveau jeton'), findsOneWidget); // seulement pour qui n'a pas voté
      await toucher(t, 'Nouveau jeton');
      await toucher(t, 'Nouveau jeton');
      expect(s.journal, contains('POST /elections/admin/3/votants/2/jeton/'));
      await passer(t);
      await toucher(t, 'Observateurs');
      await saisir(t, 'Ajouter un observateur', 'obs@exemple.test');
      await toucher(t, 'Ajouter');
      expect(s.corps['POST /elections/admin/3/observateurs/'], {'email': 'obs@exemple.test'});
      await passer(t);
    });
    testWidgets('membre en lecture seule : aucune action', (t) async {
      final s = ServeurPublication(taches: ['coord.elec.view'])..elire(geree(phase: 'vote'));
      await ouvrir(t, s, R.electionGeree('3'));
      for (final x in ['Clôturer le vote', 'Modifier l’élection', 'Conditions']) {
        expect(vu(x), findsNothing);
      }
      await toucher(t, 'Codes');
      expect(vu('Générer et imprimer'), findsNothing);
    });
    test('feuille de codes : 200 codes sur plusieurs pages', () async {
      final o = await codesPdf(ElectionGeree(geree()), [for (var i = 0; i < 200; i++) 'ENR-${i.toString().padLeft(4, '0')}-ABCD']);
      expect(String.fromCharCodes(o.take(5)), '%PDF-');
    });
    test('phase figée dès le vote', () => expect([for (final p in Phase.values) ElectionGeree({'phase': p.name}).figee], [false, false, false, true, true]));
  });

  group('auditoires', () {
    testWidgets('nommer un CP : remplacement demandé seulement si la promotion a déjà un chef', (t) async {
      final s = ServeurPublication();
      s.envois['POST /auditoires/admin/candidatures/5/'] = (c) {
        if (c['replace'] != true) return (409, 'Cette promotion a déjà un chef : Aline Mukendi. Confirmez le remplacement.');
        s.reponses['/auditoires/admin/'] = auditoires(candidature: false, chef: 'ETU-26-3333333-C');
        return null;
      };
      await ouvrir(t, s, R.auditoiresGestion);
      await toucher(t, 'Ruth Mbala');
      await toucher(t, 'Nommer chef de promotion');
      await toucher(t, 'Valider');
      expect(vu('Remplacer le chef actuel ?'), findsOneWidget);
      await toucher(t, 'Remplacer');
      expect(vu('Chef de promotion nommé.'), findsWidgets);
      expect(vu('Candidature CP'), findsNothing);
      await passer(t);
    });
    testWidgets('remplacer un chef par son matricule', (t) async {
      final s = ServeurPublication();
      await ouvrir(t, s, R.auditoiresGestion);
      await toucher(t, 'Auditoires (1)');
      await toucher(t, 'L1 Économie');
      await saisir(t, 'Matricule du nouveau chef', 'etu-26-2222222-b');
      await toucher(t, 'Remplacer le chef');
      await toucher(t, 'Remplacer');
      expect(s.corps['POST /auditoires/admin/auditoires/4/chef/'], {'matricule': 'ETU-26-2222222-B'});
      await passer(t);
    });
    testWidgets('clôture de l’année : bloquée tant que l’année n’est pas retapée, une seule année fermée', (t) async {
      final s = ServeurPublication();
      s.envois['POST /auditoires/admin/closure/'] = (_) {
        s.reponses['/auditoires/admin/'] = auditoires(annee: '2027-2028', candidature: false);
        return null;
      };
      s.perdus.add('POST /auditoires/admin/closure/');
      await ouvrir(t, s, R.auditoiresGestion);
      await toucher(t, 'Fin d’année');
      await toucher(t, 'Préparer la clôture de l’année');
      await toucher(t, 'Clôturer l’année 2026-2027');
      expect(vu('Clôturer définitivement'), findsNothing);
      await saisir(t, 'Pour confirmer, écrivez 2026-2027', '2026-2027');
      await toucher(t, 'Clôturer l’année 2026-2027');
      expect(s.journal, isNot(contains('POST /auditoires/admin/closure/')));
      await toucher(t, 'Clôturer définitivement');
      expect(s.nombre_('POST /auditoires/admin/closure/'), 1);
      expect(vu('Année académique 2027-2028'), findsOneWidget);
      await passer(t);
    });
    testWidgets('sans la tâche de clôture, la partie n’apparaît pas', (t) async {
      await ouvrir(t, ServeurPublication(taches: ['coord.aud.view']), R.auditoiresGestion);
      expect(vu('Fin d’année'), findsNothing);
      await toucher(t, 'Ruth Mbala');
      expect(find.byType(Bouton), findsNothing);
    });
  });
}
