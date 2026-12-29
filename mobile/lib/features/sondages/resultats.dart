import 'package:material_ui/material_ui.dart';

import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../design/composants.dart';
import '../../design/fichier_serveur.dart' show Jauge;
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'sondages.dart';

/// Résultats question par question : part des participants pour chaque réponse.
class ResultatsSondage extends StatelessWidget {
  const ResultatsSondage(this.s, {super.key});
  final Sondage s;
  @override
  Widget build(BuildContext context) {
    final petit = Textes.caption.copyWith(color: context.c.ink3);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
      Text(tr('{n} participant(s)', {'n': s.participants}), style: context.corps.copyWith(color: context.c.ink2)),
      for (final (i, q) in s.questions.indexed)
        Bloc(key: ValueKey(q.id), enfants: [
          TitrePartie('${i + 1}. ${isole(q.enonce)}', petit: true),
          if (q.multiple) Text(tr('Plusieurs réponses possibles'), style: petit),
          for (final x in q.lignes) Jauge(libelle: x.texte, valeur: tr('{n} voix · {p} %', {'n': x.voix, 'p': x.part}), part: x.part / 100, forte: false),
          if (q.textes.isNotEmpty)
            Bouton(tr('Lire les réponses « Autre » ({n})', {'n': q.textes.length}), petit: true, genre: Genre.secondaire, action: () {
              Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _TextesAutres(q)));
            }),
        ]),
    ]);
  }
}

class _TextesAutres extends StatelessWidget {
  const _TextesAutres(this.q);
  final Question q;
  @override
  Widget build(BuildContext context) => Ecran(barre: Barre(tr('Réponses « Autre »'), retour: () => Navigator.pop(context)), ecart: 8, longue: true, enfants: [
        TitreEcran(isole(q.enonce), texte: tr('Textes sans auteur ni date, dans un ordre au hasard.')),
        for (final (i, t) in q.textes.indexed) Bloc(key: ValueKey(i), marge: const EdgeInsets.all(12), enfants: [Text(t, style: context.corps.copyWith(color: context.c.ink))]),
      ]);
}
