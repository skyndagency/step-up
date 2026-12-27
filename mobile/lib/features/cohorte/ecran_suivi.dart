import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/reference.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'cohorte.dart';
import 'resume.dart';

const _ordre = {'deposee': 0, 'preselection': 1, 'entretien': 2, 'deliberation': 3};

(String, Ton) _statut(Dossier d) => switch (d.statut) {
      'deposee' => (tr('Dossier déposé'), Ton.info),
      'preselection' => (tr('Présélection documentaire'), Ton.attente),
      'entretien' => (tr('Entretien & test pratique'), Ton.info),
      'deliberation' => (tr('Délibération'), Ton.attente),
      'admis' => (tr('Admis(e)'), Ton.ok),
      'attente' => (tr('Liste d’attente'), Ton.attente),
      'elimine' => (tr('Éliminé (critères de base)'), Ton.erreur),
      _ => (tr('Non retenu'), Ton.erreur),
    };

String _message(Dossier d) {
  final x = {'x': d.nomCohorte};
  return switch (d.statut) {
    'deposee' => tr('Dossier déposé. Il sera examiné lors de la présélection documentaire.'),
    'preselection' => tr('Présélection documentaire en cours.'),
    'entretien' => tr('Présélection réussie : vous serez convoqué(e) à un entretien et à un test pratique.'),
    'deliberation' => tr('Le comité délibère. Vous serez prévenu(e) du résultat.'),
    'admis' => tr('Félicitations ! Vous êtes admis(e) en {x}.', x),
    'attente' => tr('Seuil atteint : vous êtes sur la liste d’attente (sous réserve des quotas).'),
    'elimine' => tr('Votre dossier ne remplit pas les critères de base du programme.'),
    _ => tr('Votre dossier n’a pas été retenu pour la {x}. Vous pourrez repostuler à la prochaine cohorte, avec votre formulaire déjà rempli.', x),
  };
}

/// Suivi d'un dossier déposé.
class EcranSuivi extends ConsumerWidget {
  const EcranSuivi(this.d, {super.key});
  final Dossier d;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (etat, ton) = _statut(d);
    final c = context.c, r = ref.watch(referenceProvider).value, rang = _ordre[d.statut] ?? 4, refus = ton == Ton.erreur;
    final etapes = [tr('Dépôt'), tr('Présélection documentaire'), tr('Entretien & test pratique'), tr('Délibération')];
    final arret = refus ? (d.statut == 'elimine' ? 1 : 3) : -1;
    return Ecran(
      barre: Barre(tr('Ma candidature'), retour: () => context.canPop() ? context.pop() : context.go(R.accueil)),
      rafraichir: () async {
        try {
          return await ref.refresh(cohorteProvider.future).then<void>((_) {});
        } catch (_) {
          if (context.mounted) dire(context, tr('Serveur injoignable : vérifiez votre connexion, puis réessayez.'));
        }
      },
      ecart: 20,
      enfants: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
          Text(d.nomCohorte.toUpperCase(), style: Textes.overline.copyWith(color: c.ink3)),
          Semantics(header: true, child: Text(tr('Dossier {x}', {'x': d.reference}), style: Textes.titleLg.copyWith(color: c.ink))),
          if (d.deposeLe != null) Text(tr('Déposé le {x}', {'x': jour(d.deposeLe)}), style: context.corps.copyWith(color: c.ink2)),
          Etiquette(etat, ton: ton),
        ]),
        Alerte([_message(d), if (rang == 4 && d.motif.isNotEmpty) tr('Motif : {x}', {'x': d.motif})].join('\n'), ton: ton, icone: ton == Ton.info ? 'pulse' : null),
        if (rang == 0) Bouton(tr('Voir ma carte de membre'), icone: 'card', action: () => context.go(R.accueil)),
        Bloc(enfants: [
          Semantics(header: true, child: Text(tr('Étapes de la sélection'), style: Textes.subtitle.copyWith(color: c.ink))),
          for (final (i, e) in etapes.indexed) _etape(context, i, e, fait: i < rang && (arret < 0 || i < arret), ici: i == rang, echec: i == arret),
        ]),
        if (d.historique.isNotEmpty)
          Bloc(enfants: [
            Semantics(header: true, child: Text(tr('Historique'), style: Textes.subtitle.copyWith(color: c.ink))),
            for (final h in d.historique.reversed)
              MergeSemantics(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${h['action'] ?? ''}', style: Textes.bodyStrong.copyWith(color: c.ink)),
                Text(jour(lireDate(h['at'])), style: Textes.caption.copyWith(color: c.ink3)),
                if ('${h['detail'] ?? ''}'.isNotEmpty) Text('${h['detail']}', style: context.corps.copyWith(color: c.ink2)),
              ])),
          ]),
        Semantics(header: true, child: Text(tr('Mon formulaire'), style: Textes.title.copyWith(color: c.ink))),
        r == null ? const Squelette(hauteur: 280) : ResumeFormulaire(d.formulaire, r, universite: '${d.j['university_name'] ?? ''}'),
      ],
    );
  }

  Widget _etape(BuildContext context, int i, String nom, {required bool fait, required bool ici, required bool echec}) {
    final c = context.c, ton = echec ? c.err : fait ? c.onBrand : ici ? c.action : c.ink3;
    return MergeSemantics(
        child: Row(children: [
      Semantics(
          label: echec ? tr('Non retenu') : fait ? tr('Étape terminée') : ici ? tr('Étape en cours') : tr('Étape à venir'),
          excludeSemantics: true,
          child: Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: echec ? c.errBg : fait ? c.brandIndigo : c.surface, shape: BoxShape.circle, border: Border.all(color: echec ? c.err : fait ? c.brandIndigo : ici ? c.action : c.lineControl, width: ici ? 2 : 1)),
              child: fait || echec ? Icone(echec ? 'x' : 'check', taille: 18, couleur: ton) : Text('${i + 1}', textScaler: TextScaler.noScaling, style: Textes.caption.copyWith(color: ton)))),
      const SizedBox(width: 12),
      Expanded(child: Text(nom, style: Textes.bodyStrong.copyWith(color: fait || ici || echec ? c.ink : c.ink3))),
    ]));
  }
}
