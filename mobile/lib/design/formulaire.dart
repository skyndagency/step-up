import 'package:material_ui/material_ui.dart';

import '../core/langue.dart';
import 'composants.dart';
import 'jetons.dart';
import 'theme.dart';

/// Formulaire plein écran. Une saisie non enregistrée ne se perd pas sans confirmation, et rien ne bouge pendant un envoi.
class EcranFormulaire extends StatelessWidget {
  const EcranFormulaire({super.key, required this.titre, required this.modifie, required this.envoi, this.erreur, required this.boutons, required this.enfants});
  final String titre;
  final bool Function() modifie;
  final bool envoi;
  final String? erreur;
  final List<Widget> boutons, enfants;

  @override
  Widget build(BuildContext context) {
    Future<void> quitter() async {
      if (modifie() && !await confirmer(context, titre: tr('Quitter sans enregistrer ?'), texte: tr('Ce que vous avez saisi sera perdu.'), oui: tr('Quitter'), danger: true)) return;
      if (context.mounted) fermer(context);
    }

    return PopScope(
        canPop: false,
        onPopInvokedWithResult: (sorti, _) {
          if (!sorti && !envoi) quitter();
        },
        child: AbsorbPointer(
            absorbing: envoi,
            child: Ecran(
                barre: Barre(titre, retour: quitter),
                ecart: 16,
                pied: [if (envoi) const LinearProgressIndicator(minHeight: 2), if (erreur != null) Alerte(erreur!, ton: Ton.erreur), ...boutons],
                enfants: enfants)));
  }
}

/// Nombre choisi avec « moins » et « plus ».
class ChampNombre extends StatelessWidget {
  const ChampNombre(this.libelle, {super.key, required this.valeur, required this.min, required this.max, required this.change, this.aide});
  final String libelle;
  final String? aide;
  final int valeur, min, max;
  final ValueChanged<int> change;
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(libelle, style: Textes.label.copyWith(color: context.c.ink2)),
          if (aide != null) Text(aide!, style: Textes.caption.copyWith(color: context.c.ink3)),
        ])),
        BoutonIcone('minus', libelle: tr('Diminuer : {x}', {'x': libelle}), couleur: valeur <= min ? context.c.ink4 : null, action: valeur <= min ? null : () => change(valeur - 1)),
        Semantics(liveRegion: true, label: '$libelle : $valeur', excludeSemantics: true, child: SizedBox(width: 32, child: Text('$valeur', textAlign: TextAlign.center, style: Textes.bodyStrong.copyWith(color: context.c.ink)))),
        BoutonIcone('plus', libelle: tr('Augmenter : {x}', {'x': libelle}), couleur: valeur >= max ? context.c.ink4 : null, action: valeur >= max ? null : () => change(valeur + 1)),
      ]);
}
