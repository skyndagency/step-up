import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/core/modeles.dart';
import 'package:stepup_mobile/features/auditoire/durees.dart';
import 'package:stepup_mobile/features/notifications/notifications.dart';

import 'organisations_test.dart' show serveurOrg;
import 'staff_test.dart' show adhesion;
import 'vie_etudiante_test.dart';

Json contact(String nom, String mat, {bool moi = false, String tel = '+243 820 111 222', String photo = ''}) => {'id': nom.length, 'name': nom, 'matricule': mat, 'phone': tel, 'photo': photo, 'me': moi, 'online': true};
Json postit(int id, String t, {String cat = 'annonce', bool lu = true, bool epingle = false, String? expire, String? archive, String couleur = 'jaune'}) =>
    {'id': id, 'kind': 'postit', 'title': '', 'text': t, 'color': couleur, 'category': cat, 'pinned': epingle, 'created_at': iso(0), 'expires_at': expire, 'archived_at': archive, 'author': 'Aline Mukendi', 'read': lu, 'mine': false, 'reaction': '', 'reactions': {'jaime': 4, 'merci': 2, 'recu': 0}};
Json personne(int id, String nom, String fonction, {int rang = 1, bool recoit = true, String photo = ''}) => {'id': id, 'nom': nom, 'fonction': fonction, 'rang': rang, 'photo': photo, 'recoit': recoit, 'bureau': 'Université de Kinshasa', 'stepup': false};
Json audience({String etat = 'attente', int numero = 0, String jour = '2031-03-04', String heure = '09:30', bool etudiant = false, int id = 7, String nom = 'Daniel Mutombo'}) => {
      'id': id, 'responsable': 3, 'nom': 'Prof. Jeanne Mbuyi', 'fonction': 'Président', 'bureau': 'Université de Kinshasa', 'lieu': 'Bâtiment A, bureau 12', 'motif': 'Retrait de mon relevé de notes', 'jour': jour, 'heure': heure, 'duree': 30, 'etat': etat, 'raison': etat == 'refuse' ? 'En mission' : '', 'numero': numero == 0 ? null : numero, 'created_at': iso(0), 'entre_le': null,
      if (etudiant) 'etudiant': {'nom': nom, 'matricule': 'ETU-26-1234567-K', 'telephone': '+243 820 111 222', 'promotion': 'Économie · Université de Kinshasa'},
    };
Json places() => {
      'mois': ['2031-03'], 'complets': <String>[], 'premier': {'jour': '2031-03-04', 'heure': '09:00'},
      'jours': [
        {'jour': '2031-03-04', 'libres': 3, 'heures': [for (final h in ['09:00', '09:30', '13:30']) {'heure': h, 'libres': 1}]},
        {'jour': '2031-03-05', 'libres': 0, 'heures': <Json>[]},
        {'jour': '2031-03-06', 'libres': 2, 'heures': [for (final h in ['10:00', '14:00']) {'heure': h, 'libres': 1}]},
      ],
    };
Json reglages(int id, String nom, String fonction, {int rang = 1, bool recoit = true, String photo = ''}) => {
      ...personne(id, nom, fonction, rang: rang, recoit: recoit, photo: photo), 'university': 'Université de Kinshasa', 'affiche': true, 'libres': 40, 'mois': ['2031-03'], 'premier': {'jour': '2031-03-04', 'heure': '09:00'}, 'par_jour': 10,
      'jours': [1, 2, 3, 4, 5], 'debut': '09:00', 'fin': '15:00', 'pause_debut': '12:00', 'pause_fin': '13:00', 'duree': 30, 'par_creneau': 1, 'tolerance': 15, 'lieu': 'Bâtiment A, bureau 12', 'fermetures': <String>[],
    };

/// Fait défiler doucement jusqu'à pouvoir toucher [x] : la hauteur d'une longue liste n'est qu'estimée.
Future<void> appuyer(WidgetTester t, String x) async {
  await remonter(t);
  final f = find.text(x).hitTestable();
  for (var i = 0; i < 30 && f.evaluate().isEmpty; i++) {
    await t.drag(find.byType(ListView).last, const Offset(0, -120), warnIfMissed: false);
    await attendre(t);
  }
  await t.tap(f.first);
  await attendre(t);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(preparer);
  setUp(() => coffre = CoffreMemoire('jeton'));

  test('temps restant, et lien d’une notification selon la personne', () {
    expect(dureeCourte(const Duration(minutes: 90)), '1 h 30');
    expect(dureeCourte(const Duration(hours: 24)), '1 j');
    expect(dureeCourte(const Duration(seconds: 20)), '1 min');
    expect(adresseDe('#/rendez-vous'), R.audiences);
    expect(adresseDe('#/rendez-vous', Utilisateur.fromJson(serveurOrg('universite').moi)), R.audiencePro);
    expect(adresseDe('#/rendez-vous', Utilisateur.fromJson({...Serveur().moi, 'role': 'coordination'})), R.audienceCoord);
  });

  testWidgets('étudiant : visage du CP, lui écrire, communiqués classés, archives', (t) async {
    final s = Serveur()..reponses['/auditoires/me/'] = auditoire(membre: {...adhesion('membre'), 'cp': contact('Aline Mukendi', 'ETU-26-1111111-A'), 'cpa': contact('Josué Ilunga', 'ETU-26-7654321-C', tel: '')});
    s.reponses['/auditoires/staff/'] = {'members': <Json>[]};
    s.reponses['/auditoires/communiques/'] = {'members': 9, 'archives': 3, 'results': [postit(1, 'Interrogation lundi.', cat: 'examen', lu: false, expire: DateTime.now().add(const Duration(minutes: 89, seconds: 30)).toUtc().toIso8601String()), postit(2, 'Horaire changé.', cat: 'horaire', epingle: true), postit(3, 'Tournoi samedi.', cat: 'vie')]};
    await ouvrir(t, s, R.auditoire);
    expect(vu('ETU-26-1111111-A'), findsOneWidget);
    expect(vu('ETU-26-7654321-C'), findsOneWidget);
    expect(vu('+243 820 111 222'), findsOneWidget);
    expect(vu('encore 1 h 30'), findsOneWidget);
    expect(vu('À lire · 1'), findsOneWidget);
    expect(vu('Épinglés · 1'), findsOneWidget);
    expect(vu('Archiver'), findsNothing);
    await toucher(t, 'Horaires (1)');
    expect(vu('Horaire changé.'), findsOneWidget);
    expect(vu('Tournoi samedi.'), findsNothing);
    s.reponses['/auditoires/communiques/'] = {'members': 9, 'results': [postit(9, 'Réunion passée.', archive: iso(0))]};
    await toucher(t, 'Archives (3)');
    expect(vu('Réunion passée.'), findsOneWidget);
    expect(vu('Aujourd’hui · 1'), findsOneWidget);
    await appuyer(t, 'Écrire');
    await toucher(t, 'Envoyer');
    expect(vu('Écrivez votre message.'), findsOneWidget);
    await saisir(t, 'Message', 'Bonjour, je serai absent.');
    await toucher(t, 'Envoyer');
    expect(s.corps['POST /auditoires/ecrire/'], containsPair('text', 'Bonjour, je serai absent.'));
    await passer(t);
  });

  testWidgets('CP : durée d’un post-it, archiver, remettre à l’affiche, liste des étudiants, copies', (t) async {
    final s = Serveur()..reponses['/auditoires/me/'] = auditoire(membre: {...adhesion('chef'), 'cp': contact('Grâce Mbuyi', 'ETU-26-3635634-X', moi: true), 'cpa': null});
    s.reponses['/auditoires/communiques/'] = {'members': 9, 'archives': 0, 'results': [postit(1, 'Interrogation lundi.')]};
    s.reponses['/auditoires/manage/'] = {'role': 'chef', 'requests': <Json>[], 'online': 1, 'members': [{'id': 1, 'name': 'Grâce Mbuyi', 'matricule': 'ETU-26-3635634-X', 'role': 'chef', 'online': true, 'photo': ''}, {'id': 2, 'name': 'Ruth Mbala', 'matricule': 'ETU-26-3333333-C', 'role': 'membre', 'online': false, 'last_seen': iso(-1), 'photo': ''}]};
    s.reponses['/rendez-vous/copie/'] = {'results': [audience(etudiant: true)]};
    await ouvrir(t, s, R.auditoire);
    await toucher(t, 'Post-it');
    await saisir(t, 'Texte du post-it', 'Cours à 10 h.');
    await toucher(t, '1 h 30');
    await toucher(t, 'Publier');
    expect(s.corps['POST /auditoires/communiques/'], allOf(containsPair('duree', 90), containsPair('category', 'annonce')));
    await passer(t);
    await toucher(t, 'Archiver');
    expect(s.corps['POST /auditoires/communiques/1/'], {'action': 'archive'});
    await passer(t);
    s.reponses['/auditoires/communiques/'] = {'members': 9, 'results': [postit(1, 'Interrogation lundi.', archive: iso(0))]};
    await toucher(t, 'Archives (0)');
    await toucher(t, 'Remettre à l’affiche');
    await toucher(t, '2 jours');
    await toucher(t, 'Remettre à l’affiche');
    expect(s.corps['POST /auditoires/communiques/1/'], {'action': 'restore', 'duree': 2880});
    await passer(t);
    await remonter(t);
    await toucher(t, 'Espace CP');
    await toucher(t, 'Liste des étudiants');
    expect(vu('Ruth Mbala'), findsOneWidget);
    await toucher(t, 'En ligne (1)');
    expect(vu('Ruth Mbala'), findsNothing);
    expect(vu('Grâce Mbuyi'), findsWidgets);
    await toucher(t, 'Hors ligne (1)');
    expect(vu('ETU-26-3333333-C'), findsOneWidget);
    Navigator.of(t.element(find.text('Liste des étudiants').last)).pop();
    await attendre(t);
    await toucher(t, 'Rendez-vous des étudiants');
    expect(vu('Daniel Mutombo'), findsOneWidget);
    expect(vu('Accorder'), findsNothing);
  });

  testWidgets('étudiant : demander, réponse perdue, une seule demande, puis le jeton', (t) async {
    final s = Serveur()..reponses['/rendez-vous/'] = {'responsables': [personne(3, 'Prof. Jeanne Mbuyi', 'Président'), personne(4, 'Marc Ilunga', 'Vice-président', rang: 2)], 'copie': 'Aline Mukendi', 'mes': <Json>[]};
    s.reponses['/rendez-vous/responsables/3/places/'] = places();
    s.envois['POST /rendez-vous/'] = (_) {
      s.reponses['/rendez-vous/'] = {'responsables': <Json>[], 'copie': 'Aline Mukendi', 'mes': [audience()]};
      return null;
    };
    s.perdus.add('POST /rendez-vous/');
    await ouvrir(t, s, R.audiences);
    await toucher(t, 'Prof. Jeanne Mbuyi');
    expect(vu('Mardi 4 mars 2031'), findsOneWidget);
    await toucher(t, '09:30');
    await toucher(t, 'Demander ce rendez-vous');
    expect(vu('Écrivez le motif de votre rendez-vous.'), findsOneWidget);
    await saisir(t, 'Motif du rendez-vous', 'Retrait de mon relevé de notes');
    expect(contient('Votre CP reçoit une copie'), findsOneWidget);
    await toucher(t, 'Demander ce rendez-vous');
    expect(s.corps['POST /rendez-vous/'], {'responsable': 3, 'motif': 'Retrait de mon relevé de notes', 'jour': '2031-03-04', 'heure': '09:30'});
    expect(s.journal.where((x) => x == 'POST /rendez-vous/'), hasLength(1));
    await remonter(t);
    expect(vu('En attente de l’accord'), findsOneWidget);
    await passer(t);
    s.reponses['/rendez-vous/'] = {'responsables': <Json>[], 'copie': '', 'mes': [audience(etat: 'valide', numero: 2)]};
    s.reponses['/rendez-vous/7/jeton/'] = {...audience(etat: 'valide', numero: 2, etudiant: true), 'tolerance': 15, 'code': 'STEPUP-RDV/abc'};
    await t.drag(find.byType(ListView).last, const Offset(0, 400));
    await attendre(t);
    await passer(t);
    await approcher(t, vu('002'));
    expect(vu('002'), findsOneWidget);
    await toucher(t, 'Annuler le rendez-vous');
    s.envois['POST /rendez-vous/7/annuler/'] = (_) {
      s.reponses['/rendez-vous/'] = {'responsables': <Json>[], 'copie': '', 'mes': [audience(etat: 'annule')]};
      return null;
    };
    await toucher(t, 'Annuler le rendez-vous');
    expect(s.journal, contains('POST /rendez-vous/7/annuler/'));
    await approcher(t, vu('Annulé'));
    expect(vu('Rendez-vous pas encore ouverts'), findsOneWidget);
    await passer(t);
  });

  testWidgets('établissement : accorder, refuser avec une raison, déplacer, accueil à la porte', (t) async {
    final s = serveurOrg('universite');
    Json gestion(List<Json> l) => {'demandes': l, 'university': 'Université de Kinshasa', 'coordination': false, 'responsables': [reglages(3, 'Prof. Jeanne Mbuyi', 'Président')]};
    s.reponses['/rendez-vous/gestion/'] = gestion([audience(etudiant: true), audience(etudiant: true, id: 8, nom: 'Ruth Mbala', heure: '10:00')]);
    s.reponses['/rendez-vous/responsables/3/places/?sauf=8'] = places();
    s.envois['POST /rendez-vous/7/decision/'] = (c) {
      s.reponses['/rendez-vous/gestion/'] = gestion([audience(etudiant: true, etat: c['accepter'] == true ? 'valide' : 'refuse', numero: 1), audience(etudiant: true, id: 8, nom: 'Ruth Mbala', heure: '10:00')]);
      return {...audience(etudiant: true, etat: 'valide', numero: 1)};
    };
    await ouvrir(t, s, R.audiencePro);
    expect(vu('Demandes (2)'), findsOneWidget);
    expect(vu('Tout accorder (2)'), findsOneWidget);
    await appuyer(t, 'Accorder');
    expect(s.corps['POST /rendez-vous/7/decision/'] ?? s.corps['POST /rendez-vous/8/decision/'], {'accepter': true});
    await passer(t);
    await appuyer(t, 'Refuser');
    await toucher(t, 'Prévenir l’étudiant');
    expect(vu('Écrivez la raison : elle est envoyée à l’étudiant.'), findsOneWidget);
    await saisir(t, 'Raison envoyée à l’étudiant', 'En mission');
    await toucher(t, 'Prévenir l’étudiant');
    expect(s.corps.values, contains(containsPair('raison', 'En mission')));
    await passer(t);
    s.envois['POST /rendez-vous/controle/'] = (c) => {...audience(etudiant: true, etat: c.containsKey('entrer') ? 'venu' : 'valide', numero: 1), 'refus': '', 'remarque': ''};
    await toucher(t, 'Accueil');
    qrMontre = 'STEPUP-RDV/abc';
    await toucher(t, 'Scanner un jeton');
    await toucher(t, 'viser');
    expect(vu('Rendez-vous valable'), findsOneWidget);
    await toucher(t, 'Laisser entrer');
    expect(s.corps['POST /rendez-vous/controle/'], {'entrer': 7});
    await approcher(t, vu('Entrée enregistrée.'));
    await passer(t);
  });

  testWidgets('établissement : ajouter un président qui reçoit, puis le voir dans l’e-Valve', (t) async {
    final s = serveurOrg('universite');
    s.reponses['/rendez-vous/gestion/'] = {'demandes': <Json>[], 'university': 'Université de Kinshasa', 'coordination': false, 'responsables': <Json>[]};
    s.reponses['/rendez-vous/direction/'] = {'etablissement': [personne(3, 'Prof. Jeanne Mbuyi', 'Président'), personne(4, 'Marc Ilunga', 'Vice-président', rang: 2)], 'stepup': <Json>[], 'gere': true};
    s.envois['POST /rendez-vous/responsables/'] = (c) => reglages(3, '${c['nom']}', '${c['fonction']}');
    await ouvrir(t, s, R.audiencePro);
    await toucher(t, 'Ajouter une personne');
    await toucher(t, 'Enregistrer');
    expect(vu('Écrivez le nom et la fonction.'), findsOneWidget);
    await saisir(t, 'Nom complet', 'Prof. Jeanne Mbuyi');
    await toucher(t, 'Choisir');
    await toucher(t, 'Président');
    await toucher(t, 'Reçoit les étudiants sur rendez-vous');
    await approcher(t, vu('Jours de réception'));
    await toucher(t, 'Enregistrer');
    expect(s.corps['POST /rendez-vous/responsables/'], allOf(containsPair('nom', 'Prof. Jeanne Mbuyi'), containsPair('recoit', true), containsPair('rang', 1), containsPair('duree', 30)));
    await passer(t);
    await approcher(t, vu('Ajouter une photo'));
    await t.pumpWidget(const SizedBox());
    await ouvrir(t, s, R.valve, mode: Brightness.dark);
    expect(vu('La direction de l’établissement'), findsOneWidget);
    expect(vu('Marc Ilunga'), findsOneWidget);
    expect(vu('Prendre rendez-vous'), findsNothing);
  });
}
