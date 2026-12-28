import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/telephone.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'ecran_points.dart';
import 'points.dart';

/// Inviter un camarade par WhatsApp, et suivre les points : inscrit, confirmé par son CP, puis versés.
class Inviter extends StatelessWidget {
  const Inviter(this.x, {super.key});
  final Invitations x;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
      TitreEcran(tr('Inviter un camarade'), texte: tr('Envoyez votre lien. Votre camarade s’inscrit avec son université. Vous gagnez {n} point(s) par personne.', {'n': x.parPersonne})),
      Bouton(tr('Inviter par WhatsApp'), icone: 'send', action: () async {
        final message = '${tr('Rejoins-moi sur STEP-Up : stages, emplois et activités pour les étudiants. Inscris-toi avec ton université ici :')}\n${x.lien}';
        if (!await ouvrirDehors(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(message)}')) && context.mounted) dire(context, tr('Lien impossible à ouvrir.'));
      }),
      Bouton(tr('Copier le lien'), genre: Genre.secondaire, action: () async {
        await Clipboard.setData(ClipboardData(text: x.lien));
        if (context.mounted) dire(context, tr('Lien copié'));
      }),
      TitrePartie(tr('Mes points d’invitation')),
      Bloc(enfants: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
          Expanded(child: ChiffrePoints('${x.rouges}', tr('en attente du CP'), couleur: c.err)),
          Expanded(child: ChiffrePoints('${x.verts}', tr('gagnés, pas encore utilisables'), couleur: c.ok)),
          Expanded(child: ChiffrePoints('${x.verses}', tr('ajoutés à vos points'))),
        ]),
      ]),
      if (x.camarades.isEmpty) Text(tr('Personne ne s’est encore inscrit avec votre lien.'), style: context.corps.copyWith(color: c.ink2)),
      for (final m in x.camarades) _Camarade(m),
      Text(tr('Si votre camarade reste inactif, le point reste ici. Il rejoint vos points dès que votre camarade devient actif.'), style: Textes.caption.copyWith(color: c.ink3)),
    ]);
  }
}

class _Camarade extends StatelessWidget {
  const _Camarade(this.m);
  final Json m;
  @override
  Widget build(BuildContext context) {
    final (etat, ton, aide) = switch (texte(m['etat'])) {
      'ROUGE' => (tr('En attente du CP'), Ton.erreur, tr('Le point sera gagné quand son CP l’aura confirmé(e) dans l’auditoire.')),
      'VERT' => (
          tr('Gagné, pas encore utilisable'),
          Ton.ok,
          [
            tr('Utilisable à partir du {x}, si votre camarade est actif.', {'x': jour(lireDate(m['utilisable_le']))}),
            tr('Connecté {n} semaine(s) sur les 4 dernières (il en faut 3).', {'n': nombre(m['semaines'])}),
            m['participe'] == true ? tr('A déjà participé.') : tr('Il lui manque une participation ou une invitation.'),
          ].join('\n')
        ),
      'BUDGET' => (tr('Gagné, en attente du budget'), Ton.attente, tr('Le point arrivera tout seul dès que STEP-Up aura approvisionné son budget.')),
      _ => (tr('Dans vos points'), Ton.info, tr('Inscrit(e) le {x}', {'x': jour(lireDate(m['inscrit_le']))})),
    };
    return Bloc(ecart: 6, enfants: [
      Row(spacing: 12, children: [Expanded(child: Text(isole(texte(m['nom'])), style: Textes.bodyStrong.copyWith(color: context.c.ink))), Text(pts(nombre(m['points'])), style: Textes.label.copyWith(color: context.c.ink2))]),
      Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(etat, ton: ton)),
      Text(aide, style: Textes.caption.copyWith(color: context.c.ink3)),
    ]);
  }
}
