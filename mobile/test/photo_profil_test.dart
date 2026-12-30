import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/coffre.dart';

import 'vie_etudiante_test.dart';

const _titre = 'Ajoutez votre photo de profil', _lieu = '/profil/photo/';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(preparer);
  setUp(() => coffre = CoffreMemoire('jeton'));

  testWidgets('la demande s’ouvre dès l’accueil ; « Plus tard » laisse un rappel', (t) async {
    final s = Serveur()..reponses[_lieu] = {'photo': '', 'demander': true};
    await ouvrir(t, s, R.accueil);
    expect(vu('Ajouter ma photo'), findsOneWidget);
    await toucher(t, 'Plus tard');
    await attendre(t);
    expect(vu('Ajouter ma photo'), findsNothing);
    await approcher(t, vu(_titre));
    expect(vu(_titre), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('validée pendant que l’accueil est ouvert : la photo est demandée sans rien toucher', (t) async {
    final s = Serveur()..reponses[_lieu] = {'photo': '', 'demander': true};
    final valide = s.moi;
    s.moi = {...valide, 'inscription': 'attente', 'matricule': null};
    await ouvrir(t, s, R.accueil);
    expect(vu('Ajouter ma photo'), findsNothing);
    expect(s.journal, isNot(contains('GET $_lieu')));
    s.moi = valide;
    await t.pump(const Duration(seconds: 31));
    await attendre(t);
    await attendre(t);
    expect(vu('Ajouter ma photo'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('photo déjà donnée : rien n’est demandé ; elle se retire dans le profil', (t) async {
    final s = Serveur()..reponses[_lieu] = {'photo': '/profil/photo/voir/?t=1.a', 'demander': false};
    s.envois['POST $_lieu'] = (_) => s.reponses[_lieu] = {'photo': '', 'demander': true};
    await ouvrir(t, s, R.accueil);
    expect(vu(_titre), findsNothing);
    await ouvrir(t, s, R.profil, mode: Brightness.dark);
    await toucher(t, 'Retirer la photo');
    expect(s.corps['POST $_lieu'], {'retirer': true});
    await attendre(t);
    expect(vu('Ajouter ma photo'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
