import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/langue.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../parcours/ecran_suppression.dart';

/// Comptes à compléter d'abord sur le site : Coordination, entreprises et universités au profil incomplet.
class EcranWebSeulement extends ConsumerWidget {
  const EcranWebSeulement({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(moiProvider)?.role;
    return Scaffold(
      appBar: const Barre(null),
      body: SafeArea(
          child: EtatVide(
              icone: 'globe',
              titre: tr('Votre espace est sur le site'),
              texte: switch (role) {
                'coordination' || 'superadmin' || 'entreprise' || 'universite' => tr('Complétez d’abord votre compte sur le site stepup.oyobiso.org, puis rouvrez l’application.'),
                _ => tr('Votre espace est sur le site stepup.oyobiso.org.'),
              },
              action: Column(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
                Bouton(tr('Se déconnecter'), genre: Genre.secondaire, icone: 'logout', action: () => ref.read(sessionProvider.notifier).deconnecter()),
                Lien(tr('Supprimer mon compte'), action: () => ouvrirSuppression(Navigator.of(context))),
              ]))),
    );
  }
}
