import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stepup_mobile/app/routes.dart';
import 'package:stepup_mobile/core/coffre.dart';
import 'package:stepup_mobile/design/fichier_serveur.dart';
import 'package:stepup_mobile/design/protection.dart';
import 'package:stepup_mobile/features/cohorte/etape_pieces.dart';

import 'vie_etudiante_test.dart' hide main;

void main() {
  final appels = <bool>[];
  setUpAll(preparer);
  setUp(() {
    appels.clear();
    coffre = CoffreMemoire('jeton');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('org.oyobiso.stepup/agenda'), (a) async {
      if (a.method == 'proteger') appels.add((a.arguments as Map)['oui'] as bool);
      return null;
    });
  });

  testWidgets('deux écrans superposés : la protection tombe avec le dernier', (t) async {
    Future<void> montrer(List<bool> l) => t.pumpWidget(Column(children: [for (final (i, x) in l.indexed) Protege(key: ValueKey(i), actif: x, child: const SizedBox())]));
    await montrer([true]);
    await montrer([true, true]);
    await montrer([true]);
    expect(appels, [true]);
    await montrer([false]);
    expect(appels, [true, false]);
    await montrer([true]);
    await montrer([]);
    expect(appels, [true, false, true, false]);
  });

  testWidgets('bulletin protégé du choix à la validation, reçu libre', (t) async {
    final s = Serveur();
    s.envois['POST /elections/3/vote/'] = (_) => {'receipt': 'R-AAAA', 'seq': 4};
    await ouvrir(t, s, R.election('3'));
    expect(appels, isEmpty);
    await toucher(t, 'Voter');
    expect(appels, [true]);
    await toucher(t, 'Aline Mukendi');
    await toucher(t, 'Relire mon bulletin');
    expect(appels, [true]);
    await saisir(t, 'Mon jeton de vote', 'VOTE-AAAA-BBBB');
    await toucher(t, 'Valider mon vote');
    expect(vu('A voté !'), findsOneWidget);
    expect(appels, [true, false]);
  });

  testWidgets('pièces : protégées pour le candidat et le jury, pas les autres fichiers', (t) async {
    final s = Serveur();
    await ouvrir(t, s, R.accueil);
    final contexte = t.element(find.byType(Navigator).last);
    Future<void> passer(Future<void> Function(WidgetRef ref) ouvre) async {
      late WidgetRef r;
      Navigator.of(contexte).push(MaterialPageRoute<void>(builder: (_) => Consumer(builder: (_, ref, _) {
            r = ref;
            return const SizedBox();
          })));
      await attendre(t);
      ouvre(r).ignore();
      await attendre(t);
      for (var i = 0; i < 2; i++) {
        Navigator.of(contexte).pop();
        await attendre(t);
      }
    }

    await passer((_) => Navigator.of(contexte).push(MaterialPageRoute<void>(builder: (_) => const EcranPiece({'srv': 5, 'name': 'carte.jpg', 'type': 'image/jpeg'}))));
    expect(appels, [true, false]);
    appels.clear();
    await passer((ref) => ouvrirFichier(contexte, ref, chemin: '/cohorte/piece/5/', titre: 'Pièce', nom: 'carte', pdf: false, protege: true));
    expect(appels, [true, false]);
    appels.clear();
    await passer((ref) => ouvrirFichier(contexte, ref, chemin: '/valve/1/', titre: 'Avis', nom: 'avis', pdf: false));
    expect(appels, isEmpty);
  });
}
