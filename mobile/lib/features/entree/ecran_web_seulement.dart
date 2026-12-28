import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/langue.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../parcours/ecran_suppression.dart';

/// Compte d'un rôle que cette version de l'application ne connaît pas.
class EcranWebSeulement extends ConsumerWidget {
  const EcranWebSeulement({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(langueProvider);
    return Scaffold(
      appBar: const Barre(null),
      body: SafeArea(
          child: EtatVide(
              icone: 'globe',
              titre: tr('Votre espace est sur le site'),
              texte: tr('Votre espace est sur le site stepup.oyobiso.org.'),
              action: Column(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
                Bouton(tr('Se déconnecter'), genre: Genre.secondaire, icone: 'logout', action: () => ref.read(sessionProvider.notifier).deconnecter()),
                Lien(tr('Supprimer mon compte'), action: () => ouvrirSuppression(Navigator.of(context))),
              ]))),
    );
  }
}
