import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/api.dart';
import 'package:stepup_mobile/core/coffre.dart';

import 'vie_etudiante_test.dart';

Json adhesion(String role, {bool staff = false, int nonLus = 0}) => {...membre(role), 'in_staff': staff || role != 'membre', 'staff_unread': nonLus, 'adjoint': ''};
Json staff(String role, {List<Json> membres = const [], bool dedans = true, int nonLus = 0}) => {'chef': 'Aline Mukendi', 'role': role, 'in_staff': dedans, 'unread': nonLus, 'max': 10, 'members': membres};
Json responsable(int id, String nom, {String cle = 'tp', bool adjoint = false}) => {'id': id, 'name': nom, 'adjoint': adjoint, 'staff_role': adjoint ? '' : cle, 'me': false};
Json mot(int id, String t, {bool mien = false, bool orientation = false, List<String>? lus, List<String>? non}) => {'id': id, 'text': t, 'orientation': orientation, 'created_at': iso(0), 'author': mien ? 'Grâce Mbuyi' : 'Aline Mukendi', 'mine': mien, 'can_delete': mien, 'read': ?lus, 'unread': ?non};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(preparer);
  setUp(() => coffre = CoffreMemoire('jeton'));

  testWidgets('CP : nommer son adjoint, désigner un responsable, le retirer', (t) async {
    final s = Serveur()..reponses['/auditoires/me/'] = auditoire(membre: adhesion('chef'));
    s.reponses['/auditoires/staff/'] = staff('chef');
    s.envois['POST /auditoires/members/2/adjoint/'] = (_) {
      s.reponses['/auditoires/staff/'] = staff('chef', membres: [responsable(2, 'Ruth Mbala', adjoint: true)]);
      return null;
    };
    await ouvrir(t, s, R.auditoire);
    await toucher(t, 'Staff du CP');
    expect(contient('Vous n’avez pas encore d’adjoint'), findsOneWidget);
    await toucher(t, 'Désigner un membre');
    await toucher(t, 'Désigner');
    expect(vu('Choisissez un membre.'), findsOneWidget);
    await toucher(t, 'Choisir');
    await toucher(t, 'Ruth Mbala');
    await toucher(t, 'Désigner');
    expect(s.journal, contains('POST /auditoires/members/2/adjoint/'));
    expect(vu('Staff : 1 sur 10'), findsOneWidget);
    expect(contient('Vous n’avez pas encore d’adjoint'), findsNothing);
    s.envois['POST /auditoires/members/2/adjoint/'] = (_) {
      s.reponses['/auditoires/staff/'] = staff('chef');
      return null;
    };
    await passer(t);
    await toucher(t, 'Retirer');
    await toucher(t, 'Retirer');
    expect(vu('Staff : 0 sur 10'), findsOneWidget);
  });

  testWidgets('CP : staff complet, plus de désignation', (t) async {
    final s = Serveur()..reponses['/auditoires/me/'] = auditoire(membre: adhesion('chef'));
    s.reponses['/auditoires/staff/'] = staff('chef', membres: [for (var i = 0; i < 10; i++) responsable(i + 10, 'Membre $i', adjoint: i == 0)]);
    await ouvrir(t, s, R.auditoire);
    await toucher(t, 'Staff du CP');
    await approcher(t, vu('Votre staff est complet : retirez d’abord quelqu’un pour désigner une autre personne.'));
    expect(vu('Désigner un membre'), findsNothing);
  });

  testWidgets('simple membre : voit les responsables, pas le groupe', (t) async {
    final s = Serveur()..reponses['/auditoires/me/'] = auditoire(membre: adhesion('membre'));
    s.reponses['/auditoires/staff/'] = staff('membre', dedans: false, membres: [responsable(4, 'Paul Tshala')]);
    await ouvrir(t, s, R.auditoire, mode: Brightness.dark);
    await toucher(t, 'Staff du CP');
    expect(vu('Suivi des TP'), findsOneWidget);
    expect(vu('Groupe du staff'), findsNothing);
    expect(vu('Retirer'), findsNothing);
  });

  testWidgets('groupe : orientation, qui a lu, envoi répété avec la même clé après une coupure', (t) async {
    final s = Serveur()..reponses['/auditoires/me/'] = auditoire(membre: adhesion('chef'));
    s.reponses['/auditoires/staff/'] = staff('chef', membres: [responsable(4, 'Paul Tshala')]);
    final o = mot(1, 'Priorité aux TP', mien: true, orientation: true, lus: ['Paul Tshala'], non: ['Ruth Mbala']);
    s.reponses['/auditoires/staff/messages/'] = {'role': 'chef', 'more': false, 'orientation': o, 'results': [o]};
    s.perdus.add('POST /auditoires/staff/messages/');
    await ouvrir(t, s, R.auditoire);
    await toucher(t, 'Staff du CP');
    await toucher(t, 'Groupe du staff');
    expect(vu('Dernière orientation'), findsOneWidget);
    expect(contient('Pas encore lu : '), findsOneWidget);
    await saisir(t, 'Écrire au staff', 'Réunion à 14 h');
    await toucher(t, 'Envoyer');
    final cle = s.corps['POST /auditoires/staff/messages/']!['cle'];
    await passer(t);
    s.perdus.clear();
    await toucher(t, 'Envoyer');
    expect(s.corps['POST /auditoires/staff/messages/'], {'text': 'Réunion à 14 h', 'orientation': false, 'cle': cle});
    expect(cle, isNotEmpty);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('groupe : retiré du staff, l’écran se ferme', (t) async {
    final s = Serveur()..reponses['/auditoires/me/'] = auditoire(membre: adhesion('membre', staff: true, nonLus: 2));
    s.reponses['/auditoires/staff/'] = staff('membre', membres: [responsable(1, 'Grâce Mbuyi')], nonLus: 2);
    s.reponses['/auditoires/staff/messages/'] = {'role': 'membre', 'more': false, 'orientation': null, 'results': [mot(3, 'Bonjour')]};
    await ouvrir(t, s, R.auditoire);
    expect(vu('2 message(s) non lu(s) dans le groupe'), findsOneWidget);
    await toucher(t, 'Staff du CP');
    await toucher(t, 'Groupe du staff (2 non lu(s))');
    expect(vu('Bonjour'), findsOneWidget);
    expect(contient('Orientation du CP'), findsNothing);
    s.interdits.add('/auditoires/staff/messages/');
    await t.pump(const Duration(seconds: 16));
    await attendre(t);
    expect(vu('Bonjour'), findsNothing);
    expect(vu('Vous ne faites plus partie du staff.'), findsWidgets);
    await passer(t);
  });

  Json com({String signe = '', bool cp = false}) => {'id': 4, 'kind': 'postit', 'title': '', 'text': 'Cours annulé demain.', 'color': 'rose', 'pinned': false, 'created_at': iso(0), 'author': 'Aline Mukendi', 'read': true, 'mine': cp, 'reaction': signe, 'reactions': {'jaime': 0, 'merci': 3, 'recu': 0}, if (cp) ...{'reads': 5, 'audience': 8}};

  testWidgets('étudiant : poser un signe, en changer, refus du serveur annulé', (t) async {
    final s = Serveur()..reponses['/auditoires/me/'] = auditoire(membre: adhesion('membre'));
    s.reponses['/auditoires/communiques/'] = {'members': 9, 'results': [com()]};
    await ouvrir(t, s, R.auditoire);
    await toucher(t, '🙏 Merci · 3');
    expect(s.corps['POST /auditoires/communiques/4/'], {'action': 'react', 'reaction': 'merci'});
    expect(vu('🙏 Merci · 4'), findsOneWidget);
    s.envois['POST /auditoires/communiques/4/'] = (_) => (500, 'Panne');
    await toucher(t, '✅ Bien reçu');
    expect(vu('🙏 Merci · 4'), findsOneWidget);
    expect(vu('✅ Bien reçu'), findsOneWidget);
    expect(contient('Qui a lu'), findsNothing);
    await passer(t);
  });

  testWidgets('CP : qui n’a pas lu, puis qui a lu', (t) async {
    final s = Serveur()..reponses['/auditoires/me/'] = auditoire(membre: adhesion('chef'));
    s.reponses['/auditoires/communiques/'] = {'members': 8, 'results': [com(cp: true)]};
    s.reponses['/auditoires/communiques/4/lecteurs/'] = {'read': [{'id': 2, 'name': 'Ruth Mbala', 'matricule': 'ETU-26-3333333-C', 'read_at': iso(0), 'reaction': 'merci'}], 'unread': [{'id': 3, 'name': 'Paul Tshala', 'matricule': 'ETU-26-2222222-B'}]};
    await ouvrir(t, s, R.auditoire);
    expect(vu('👍 J’aime'), findsNothing, reason: 'le CP ne réagit pas à son propre message');
    await toucher(t, 'Qui a lu : 5 sur 8');
    expect(vu('Paul Tshala'), findsOneWidget);
    expect(vu('Ruth Mbala'), findsNothing);
    await toucher(t, 'Lu (1)');
    expect(vu('Ruth Mbala'), findsOneWidget);
    expect(contient(' · 🙏 Merci'), findsOneWidget);
  });

  testWidgets('accueil : la promotion sans CP mène à la candidature', (t) async {
    final s = Serveur()..reponses['/auditoires/me/'] = {...auditoire(), 'cp_open': true};
    await ouvrir(t, s, R.accueil);
    await toucher(t, 'Devenir chef de promotion');
    expect(vu('Me porter candidat'), findsOneWidget);
  });
}
