import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/lecture.dart';
import 'package:stepup_mobile/design/composants.dart';
import 'package:stepup_mobile/features/coordination/coordination.dart';
import 'package:stepup_mobile/features/coordination/jury.dart';

import 'cohorte_test.dart' show formulaire;
import 'coordination_test.dart' show ServeurCoord;
import 'vie_etudiante_test.dart' hide main;

const _cohorte = {'id': 1, 'number': 1, 'code': 'C1', 'name': 'Cohorte 1', 'year': '2026-2027', 'state': 'candidatures', 'apply_open': '2026-10-01', 'apply_close': '2027-01-31', 'seuil': 65, 'seuil_etranger': 80, 'places': 30, 'dossiers': 2};
const _ids = ['c1', 'c2', 'c3', 'c4', 'c5'];

Json dossier(int n, String nom, String statut, {Map<String, Json> evals = const {}, num score = 0, int completes = 0, Json elim = const {}, int jours = 1}) => {
      'id': 'sd-$n', 'srv': n, 'ref': 'C1-027-000$n', 'status': statut, 'form': formulaire(complet: true), 'pieces': {'identite': {'name': 'carte.pdf', 'size': 20480, 'type': 'application/pdf', 'srv': 9}, 'cv': {'name': 'CV STEP-Up en ligne', 'online': true, 'size': 0}},
      'elim': elim, 'mobilite': {}, 'decision': null, 'history': [{'at': iso(-1), 'actor': nom, 'role': 'etudiant', 'action': 'Dossier déposé', 'detail': ''}], 'submitted_at': iso(-jours), 'university_name': 'Université de Kinshasa',
      'student': {'name': nom, 'email': 'e$n@exemple.test', 'matricule': 'ETU-26-000000$n-A'}, 'score': {'total': score, 'complete': completes, 'jurors': evals.length, 'per': {}}, 'cohort': _cohorte, 'evals': evals, 'cv': null,
    };
Json grille(num v, {String jure = 'Paul Tshala', String mot = ''}) => {'scores': {for (final c in _ids) c: v}, 'comment': mot, 'juror': jure, 'at': iso(0)};

/// Règles du serveur (backend/cohorte/flow.py) réduites à ce que les écrans utilisent.
class ServeurJury extends ServeurCoord {
  ServeurJury(this.d, {super.taches}) {
    reponses['/cohorte/sync/'] = {'cohorts': [_cohorte], 'selected': 1, 'list': [d]};
    envois['POST /cohorte/1/'] = (c) {
      switch (c['action']) {
        case 'checks':
          d[c['kind'] as String] = {...objet(d[c['kind']]), ...objet(c['values'])};
        case 'eval':
          d['evals'] = {...objet(d['evals']), 'srv-u9': {'scores': c['scores'], 'comment': c['comment'], 'juror': 'Aline Mukendi'}};
          final n = objet(c['scores']).values.whereType<num>();
          d['score'] = {'total': n.fold<num>(0, (a, b) => a + b), 'complete': n.length == 5 ? 1 : 0, 'jurors': 1};
        case 'advance':
          d['status'] = c['to'];
          d['decision'] = {'motif': c['motif'], 'by': 'Aline Mukendi', 'at': iso(0), 'score': objet(d['score'])['total']};
      }
      return {'ok': true};
    };
  }
  final Json d;
}

Json recue(String statut, {List<Json> histoire = const [], String motif = ''}) => {
      'id': 'sa-5', 'srv': 5, 'ref': 'CAN-0005', 'offer_id': 'so-2', '_student': {'name': 'Grâce Mbuyi', 'email': 'e1@exemple.test', 'univ': 'Université de Kinshasa', 'matricule': 'ETU-26-1111111-A'}, '_entreprise': {'name': 'Rawbank'},
      'letter': 'Je souhaite rejoindre votre équipe.', 'submitted_at': iso(-5), 'withdrawn': false, 'coord': {'status': statut, 'checklist': {}, 'motif': motif, 'note': ''}, 'ent': {'status': null, 'interview': null}, 'history': histoire,
      'cv': {'updated_at': iso(-2), 'personal': {'full_name': 'Grâce Mbuyi', 'title': 'Économiste'}},
    };

class ServeurOffres extends ServeurCoord {
  ServeurOffres({super.taches, String statut = 'a_examiner'}) {
    _mettre(recue(statut));
    envois['POST /jobs/candidatures/5/'] = (c) {
      if (c['action'] == 'review') _mettre(recue('${c['decision']}', motif: '${c['motif']}'));
      return {'application': {}};
    };
  }
  void _mettre(Json a) => reponses['/jobs/sync/'] = {'offers': [{'id': 'so-2', 'srv': 2, 'titre': 'Analyste crédit', 'contrat': 'STAGE_PRO', 'statut': 'publiee', 'profil': 'Rigueur.', 'ville': 'Kinshasa', '_entreprise': {'name': 'Rawbank'}}], 'applications': [a]};
}

final _base = {'statut': true, 'integrite': true, 'disponibilite': true};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(preparer);
  setUp(() => coffre = CoffreMemoire('jeton'));

  test('lecture d’un dossier : notes, autres jurés, vues', () {
    final d = DossierJury(dossier(1, 'Grâce', 'entretien', evals: {'srv-u9': {'scores': {'c1': 12.5, 'c2': '', 'c3': null}, 'comment': 'Bien', 'juror': 'Aline'}, 'srv-u4': grille(10, mot: 'Solide')}, score: 50, completes: 1));
    expect(d.notesDe(9), {'c1': 12.5});
    expect(d.autres(9), [('Paul Tshala', 50.0, true, 'Solide')]);
    expect([d.dans(Vue.entretien), d.dans(Vue.traiter), d.dans(Vue.tous)], [true, false, true]);
    expect(d.correspond('etu26 0000001') && d.correspond('grace kin'), isTrue);
    expect(points(12.5), '12,5');
    expect(points(12), '12');
    expect(d.etranger, isFalse);
  });
  test('file : un complément renvoyé repart de sa date ; un dossier Cohorte n’est pas urgent', () {
    final r = Recrutement({'offers': [], 'applications': [recue('a_examiner', histoire: [{'action': 'Complément envoyé', 'at': iso(0)}])]});
    final l = file(const [], const [], dossiers: [DossierJury(dossier(1, 'Ancien', 'deposee', jours: 30)), DossierJury(dossier(2, 'Fini', 'admis'))], recrutement: r);
    expect(l.map((t) => (t.titre, t.urgence)), [('Ancien', Urgence.jour), ('Grâce Mbuyi', Urgence.jour)]);
  });

  testWidgets('présélection : trois critères, puis convocation', (t) async {
    final s = ServeurJury(dossier(1, 'Grâce Mbuyi', 'deposee'));
    await ouvrir(t, s, R.accueil);
    expect(vu('Dossier Cohorte à ouvrir · C1-027-0001'), findsOneWidget);
    await toucher(t, 'Cohortes');
    await toucher(t, 'Grâce Mbuyi');
    await toucher(t, 'Ouvrir la présélection documentaire');
    expect(s.d['status'], 'preselection');
    await toucher(t, 'Valider et convoquer à l’entretien');
    expect(vu('Valider la présélection ?'), findsNothing); // bouton éteint
    for (final x in eliminatoires().values) {
      await toucher(t, x);
    }
    expect(s.d['elim'], _base);
    await toucher(t, 'Valider et convoquer à l’entretien');
    await toucher(t, 'Valider et prévenir');
    expect(s.d['status'], 'entretien');
    await passer(t);
  });

  testWidgets('grille : notes au demi-point, enregistrement avant toute décision', (t) async {
    final s = ServeurJury(dossier(1, 'Grâce Mbuyi', 'entretien', elim: _base));
    await ouvrir(t, s, R.jury);
    await toucher(t, 'Entretien & test (1)');
    await toucher(t, 'Grâce Mbuyi');
    final plus = find.byWidgetPredicate((w) => w is BoutonIcone && w.icone == 'plus');
    for (var i = 0; i < 5; i++) {
      await t.ensureVisible(plus.at(i));
      await attendre(t);
      await t.tap(plus.at(i));
      await attendre(t);
    }
    expect(vu('2,5/100'), findsOneWidget);
    expect(vu('Passer en délibération'), findsNothing);
    await toucher(t, 'Enregistrer ma grille');
    expect(objet(s.corps['POST /cohorte/1/']!['scores']), {for (final c in _ids) c: .5});
    await passer(t);
    await toucher(t, 'Passer en délibération');
    expect(s.d['status'], 'deliberation');
    expect(contient('sous le seuil de 65'), findsOneWidget);
    expect(vu('Admettre en Cohorte 1'), findsNothing);
    await passer(t);
  });

  testWidgets('une grille modifiée n’est pas perdue sans confirmation', (t) async {
    final s = ServeurJury(dossier(1, 'Grâce Mbuyi', 'entretien'));
    await ouvrir(t, s, R.jury);
    await toucher(t, 'Entretien & test (1)');
    await toucher(t, 'Grâce Mbuyi');
    await saisir(t, 'Mon commentaire (facultatif)', 'Très motivée');
    await t.binding.handlePopRoute();
    await attendre(t);
    expect(vu('Quitter sans enregistrer ?'), findsOneWidget);
    await toucher(t, 'Annuler');
    expect(vu('Très motivée'), findsOneWidget);
  });

  testWidgets('délibération : admettre, réponse perdue mais enregistrée', (t) async {
    final s = ServeurJury(dossier(1, 'Grâce Mbuyi', 'deliberation', score: 72.5, completes: 2))..perdus.add('POST /cohorte/1/');
    await ouvrir(t, s, R.jury);
    await toucher(t, 'Délibération (1)');
    await toucher(t, 'Grâce Mbuyi');
    await toucher(t, 'Admettre en Cohorte 1');
    expect(s.corps, isEmpty);
    expect(contient('72,5/100'), findsWidgets);
    await toucher(t, 'Admettre');
    expect(s.d['status'], 'admis');
    expect(contient('Matricule : ETU-26-0000001-A'), findsOneWidget);
    expect(vu('Ne pas retenir'), findsNothing);
    await passer(t);
  });

  testWidgets('délibération : non retenu, motif obligatoire', (t) async {
    final s = ServeurJury(dossier(1, 'Grâce Mbuyi', 'deliberation', score: 40, completes: 1));
    await ouvrir(t, s, R.jury);
    await toucher(t, 'Délibération (1)');
    await toucher(t, 'Grâce Mbuyi');
    await toucher(t, 'Ne pas retenir');
    await toucher(t, 'Confirmer et prévenir');
    expect(s.corps, isEmpty);
    await toucher(t, 'Quotas atteints pour le volet choisi.');
    await toucher(t, 'Confirmer et prévenir');
    expect(s.corps['POST /cohorte/1/'], {'action': 'advance', 'to': 'non_retenu', 'motif': 'Quotas atteints pour le volet choisi.'});
    expect(contient('Motif : Quotas atteints'), findsOneWidget);
    await passer(t);
  });

  testWidgets('refus du serveur : message affiché, dossier relu', (t) async {
    final s = ServeurJury(dossier(1, 'Grâce Mbuyi', 'deposee'));
    s.envois['POST /cohorte/1/'] = (_) {
      s.d['status'] = 'preselection';
      return (400, 'Étape impossible.');
    };
    await ouvrir(t, s, R.jury);
    await toucher(t, 'Grâce Mbuyi');
    await toucher(t, 'Ouvrir la présélection documentaire');
    expect(vu('Étape impossible.'), findsWidgets);
    expect(vu('Valider et convoquer à l’entretien'), findsOneWidget);
    await passer(t);
  });

  testWidgets('membre qui lit seulement : aucune note ni décision ; pièces et formulaire', (t) async {
    final s = ServeurJury(dossier(1, 'Grâce Mbuyi', 'deposee'), taches: ['coord.coh.view']);
    await ouvrir(t, s, R.jury, mode: Brightness.dark);
    await toucher(t, 'Grâce Mbuyi');
    expect(vu('Ouvrir la présélection documentaire'), findsNothing);
    expect(vu('3. Ma grille sur 100'), findsNothing);
    expect(find.byType(Coche), findsNothing);
    await toucher(t, 'Pièces et CV');
    expect(contient('carte.pdf'), findsOneWidget);
    expect(vu('Relevé de notes : non fourni'), findsOneWidget);
    await toucher(t, 'Formulaire');
    expect(contient('A · '), findsWidgets);
    await toucher(t, 'Historique');
    expect(vu('Dossier déposé'), findsWidgets);
    expect(s.journal.where((x) => x.contains('/jobs/') || x.contains('/auth/inscriptions/')), isEmpty);
  });

  testWidgets('candidature : transmettre avec une grille incomplète', (t) async {
    final s = ServeurOffres();
    await ouvrir(t, s, R.candidatures);
    await toucher(t, 'Grâce Mbuyi');
    await toucher(t, 'Profil conforme à l’offre');
    await saisir(t, 'Mot pour l’entreprise (facultatif)', 'À recevoir.');
    await toucher(t, 'Valider et transmettre');
    expect(vu('Grille incomplète'), findsOneWidget);
    await toucher(t, 'Transmettre');
    expect(s.corps['POST /jobs/candidatures/5/'], {'action': 'review', 'decision': 'validee', 'checklist': {'profil': true, 'cv': false, 'lettre': false, 'eligibilite': false}, 'note': '', 'motif': '', 'message': 'À recevoir.'});
    expect(find.text('Tout est traité'), findsOneWidget);
    await passer(t);
  });

  testWidgets('candidature : complément, réponse perdue ; note interne', (t) async {
    final s = ServeurOffres();
    await ouvrir(t, s, R.candidatures);
    await toucher(t, 'Grâce Mbuyi');
    await saisir(t, 'Note interne (facultatif)', 'À revoir');
    await toucher(t, 'Enregistrer la grille et la note');
    expect(s.corps['POST /jobs/candidatures/5/']!['action'], 'note');
    await passer(t);
    s.perdus.add('POST /jobs/candidatures/5/');
    await toucher(t, 'Demander un complément');
    await toucher(t, 'Pièces justificatives manquantes.');
    await toucher(t, 'Envoyer la demande');
    expect(contient('Complément demandé. L’étudiant est prévenu.'), findsWidgets);
    await passer(t);
  });

  testWidgets('candidature déjà transmise, ou membre sans droit : aucune décision', (t) async {
    final s = ServeurOffres(statut: 'validee');
    await ouvrir(t, s, R.candidatures);
    expect(find.text('Grâce Mbuyi'), findsNothing);
    await toucher(t, 'Transmises (1)');
    await toucher(t, 'Grâce Mbuyi');
    expect(contient('Transmise à Rawbank'), findsOneWidget);
    expect(vu('Valider et transmettre'), findsNothing);
    final m = ServeurOffres(taches: ['coord.cand.view']);
    await ouvrir(t, m, R.candidatures);
    await toucher(t, 'Grâce Mbuyi');
    expect(vu('Valider et transmettre'), findsNothing);
    expect(find.byType(Coche), findsNothing);
  });

  testWidgets('candidature déjà refusée par un collègue : rien n’est envoyé', (t) async {
    final s = ServeurOffres();
    await ouvrir(t, s, R.candidatures);
    await toucher(t, 'Grâce Mbuyi');
    s._mettre(recue('refusee', motif: 'Doublon'));
    await toucher(t, 'Valider et transmettre');
    await toucher(t, 'Transmettre');
    expect(s.corps, isEmpty);
    expect(contient('déjà été traitée'), findsWidgets);
    expect(contient('Motif : Doublon'), findsOneWidget);
    expect(vu('Valider et transmettre'), findsNothing);
    await passer(t);
  });

  testWidgets('note d’un collègue gardée ; motif repris après un envoi manqué', (t) async {
    final s = ServeurOffres();
    await ouvrir(t, s, R.candidatures);
    await toucher(t, 'Grâce Mbuyi');
    final a = recue('a_examiner');
    a['coord'] = {...objet(a['coord']), 'note': 'Vu avec la banque', 'checklist': {'cv': true}};
    s._mettre(a);
    s.envois['POST /jobs/candidatures/5/'] = (_) => (500, '');
    await toucher(t, 'Ne pas transmettre');
    await saisir(t, 'Motif envoyé à l’étudiant', 'Motif long et précis');
    await toucher(t, 'Refuser et prévenir');
    final c = s.corps['POST /jobs/candidatures/5/']!;
    expect((c['note'], objet(c['checklist'])['cv']), ('Vu avec la banque', true));
    await passer(t);
    await toucher(t, 'Ne pas transmettre');
    expect(vu('Motif long et précis'), findsOneWidget);
  });

  testWidgets('cohorte en préparation : la file montre celle dont la sélection court', (t) async {
    final s = ServeurJury(dossier(1, 'Grâce Mbuyi', 'deposee'));
    final bonne = s.reponses['/cohorte/sync/'];
    s.reponses['/cohorte/sync/'] = {'cohorts': [{..._cohorte, 'state': 'selection'}, {..._cohorte, 'number': 2, 'name': 'Cohorte 2', 'state': 'preparation'}], 'selected': 2, 'list': []};
    s.apresLecture['/cohorte/sync/'] = () => s.reponses['/cohorte/sync/'] = bonne;
    await ouvrir(t, s, R.accueil);
    expect(contient('Dossier Cohorte à ouvrir'), findsOneWidget);
  });
}
