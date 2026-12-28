import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../design/apercu_pdf.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../campagnes/activation.dart';
import '../emplois/emplois.dart' show texte;
import 'ecran_demande.dart';
import 'lettre.dart';
import 'stage.dart';

/// « 16 », « 16.5 » : le serveur envoie toujours une décimale.
String note20(Object? n) => n is num && n == n.roundToDouble() ? '${n.round()}' : texte(n);

String periode(String debut, String fin) => tr('Du {a} au {b}', {'a': jour(lireDate(debut)), 'b': jour(lireDate(fin))});

/// « Mon stage académique » : demande d'autorisation, code et lettre, stages et cotation.
class EcranStage extends ConsumerStatefulWidget {
  const EcranStage({super.key});
  @override
  ConsumerState<EcranStage> createState() => _EcranStageState();
}

class _EcranStageState extends ConsumerState<EcranStage> {
  bool _anciennes = false, _stages = false;

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    return EcranCharge<EtatStage>(
        etat: ref.watch(stageProvider),
        titre: tr('Stage académique'),
        onglets: BandeOnglets(options: {'d': tr('Demande et code'), 's': tr('Mes stages')}, valeur: _stages ? 's' : 'd', change: (v) => setState(() => _stages = v == 's')),
        retour: () => context.canPop() ? context.pop() : context.go(R.accueil),
        recharger: () => ref.refresh(stageProvider.future),
        pied: (s) => [
              if (s.peutDemander && !_stages)
                Bouton(tr('Demander mon code de stage'), icone: 'key', action: () {
                  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranDemande(s)));
                })
            ],
        enfants: (s) {
          // La dernière demande reste en vue tant qu'elle n'a pas donné de code ; validée, c'est le code qui compte.
          final derniere = s.demandes.firstOrNull, vue = derniere == null || derniere.statut == 'approved' ? null : derniere;
          final autres = [for (final d in s.demandes) if (d != vue) d];
          if (_stages) return s.stages.isEmpty ? [EtatVide(icone: 'key', titre: tr('Aucun stage pour le moment'), texte: tr('Votre stage s’affiche ici dès qu’une entreprise l’a validé, puis avec votre cotation.'))] : [for (final x in s.stages) _stage(context, x)];
          return [
            TitreEcran(tr('Mon stage académique'), texte: tr('Choisissez 2 entreprises et envoyez votre demande. Une fois validée, vous recevez votre code et votre lettre officielle.')),
            if (!s.peutDemander && !s.enAttente && !s.codes.any((c) => c.actif) && s.blocage.isNotEmpty) Alerte(tr(s.blocage), ton: Ton.attente, icone: 'key'),
            if (!s.peutDemander && s.blocage.contains('pas encore inscrit')) DemandeActivation(genres: const ['universite', 'stage'], etablissement: texte((s.contexte['university'] as Map?)?['name'])),
            if (vue != null) _demande(context, vue, encore: s.peutDemander),
            for (final c in s.codes) _code(context, c),
            if (autres.isNotEmpty) ...[
              Bouton(_anciennes ? tr('Masquer les demandes précédentes') : tr('Demandes précédentes ({n})', {'n': autres.length}), genre: Genre.discret, action: () => setState(() => _anciennes = !_anciennes)),
              if (_anciennes)
                for (final d in autres)
                  Bloc(ecart: 4, enfants: [
                    Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(d.etat.$1, ton: d.etat.$2)),
                    Text(d.entreprises.map((e) => e.nom).join(' · '), style: Textes.bodyStrong.copyWith(color: context.c.ink)),
                    Text(tr('Envoyée le {x}', {'x': jour(lireDate(d.creeLe))}), style: Textes.caption.copyWith(color: context.c.ink3)),
                    if (d.motif.isNotEmpty) Text(tr('Motif : {x}', {'x': d.motif}), style: context.corps.copyWith(color: context.c.ink2)),
                  ]),
            ],
          ];
        });
  }

  Widget _ligne(BuildContext context, String nom, String ville, {String reponse = '', String motif = ''}) {
    final c = context.c, r = reponse.isEmpty ? null : nomReponse(reponse);
    return MergeSemantics(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
      Text(nom, style: Textes.bodyStrong.copyWith(color: c.ink)),
      if (ville.isNotEmpty) Text(ville, style: Textes.caption.copyWith(color: c.ink3)),
      if (r != null) Padding(padding: const EdgeInsets.only(top: 2), child: Etiquette(r.$1, ton: r.$2)),
      if (motif.isNotEmpty) Text(tr('Motif : {x}', {'x': motif}), style: context.corps.copyWith(color: c.ink2)),
    ]));
  }

  Widget _demande(BuildContext context, DemandeStage d, {required bool encore}) {
    final refus = d.statut == 'rejected';
    return Bloc(accent: true, enfants: [
      Wrap(spacing: 12, runSpacing: 4, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [TitrePartie(tr('Ma demande'), petit: true), Etiquette(d.etat.$1, ton: d.etat.$2)]),
      LigneEtape(1, tr('Demande envoyée'), fait: true),
      LigneEtape(2, tr('Validation par votre établissement'), ici: !refus, echec: refus),
      LigneEtape(3, tr('Code et lettre disponibles')),
      if (refus)
        Alerte([d.motif.isEmpty ? tr('Demande refusée.') : tr('Demande refusée. Motif : {x}', {'x': d.motif}), if (encore) tr('Vous pouvez en déposer une nouvelle.')].join('\n'), ton: Ton.erreur)
      else
        Text(tr('En attente du Département des stages de {x}.', {'x': d.etablissement}), style: context.corps.copyWith(color: context.c.ink2)),
      Divider(color: context.c.line),
      for (final e in d.entreprises) _ligne(context, e.nom, e.ville),
      Text(periode(d.debut, d.fin), style: context.corps.copyWith(color: context.c.ink2)),
      Text(tr('Envoyée le {x}', {'x': jour(lireDate(d.creeLe))}), style: Textes.caption.copyWith(color: context.c.ink3)),
    ]);
  }

  Widget _code(BuildContext context, CodeStage k) {
    final c = context.c;
    final (etat, ton) = k.etat;
    return Bloc(accent: k.actif, enfants: [
      Wrap(spacing: 12, runSpacing: 4, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [TitrePartie(tr('Code d’autorisation'), petit: true), Etiquette(etat, ton: ton)]),
      Align(alignment: AlignmentDirectional.centerStart, child: PastilleMatricule(k.code)),
      Text(periode(texte(k.lettre['debut']), texte(k.lettre['fin'])), style: context.corps.copyWith(color: c.ink2)),
      if (texte(k.lettre['encadreur']).isNotEmpty) Text(tr('Encadreur académique : {x}', {'x': texte(k.lettre['encadreur'])}), style: context.corps.copyWith(color: c.ink2)),
      if (k.statut == 'revoked')
        Alerte(k.motifRevocation.isEmpty ? tr('Votre établissement a révoqué ce code.') : tr('Votre établissement a révoqué ce code. Motif : {x}', {'x': k.motifRevocation}), ton: Ton.erreur)
      else ...[
        if (k.entreprises.isNotEmpty) ...[
          Divider(color: c.line),
          Text(tr('Valable uniquement auprès de :'), style: Textes.caption.copyWith(color: c.ink3)),
          for (final e in k.entreprises) _ligne(context, e.nom, e.ville, reponse: e.reponse, motif: e.motif),
        ],
        if (k.actif) Text(tr('Présentez ce code et la lettre aux entreprises, ou postulez à leurs offres « Stage académique ». Il se verrouille dès que l’une d’elles valide votre stage.'), style: Textes.caption.copyWith(color: c.ink3)),
        Bouton(tr('Voir ma lettre de stage (PDF)'), icone: 'dl', genre: k.actif ? Genre.principal : Genre.secondaire, action: () {
          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranPdf(titre: tr('Lettre de stage'), fichier: 'Lettre de stage - ${k.code}', faire: () async => (octets: await construireLettre(k), avis: ''))));
        }),
        if (k.actif)
          Bouton(tr('Copier le code'), genre: Genre.secondaire, action: () async {
            await Clipboard.setData(ClipboardData(text: k.code));
            if (context.mounted) dire(context, tr('Code copié'));
          }),
      ],
    ]);
  }

  Widget _stage(BuildContext context, Stage s) {
    final c = context.c, note = s.cotation, avis = (note?['appreciations'] as Map?) ?? const {}, reco = nomRecommandation(texte(note?['recommandation']));
    Widget detail(String l, Object? v) => Text(tr('{l} : {v}', {'l': l, 'v': texte(v)}), style: context.corps.copyWith(color: c.ink2));
    return Bloc(enfants: [
      Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
        Text(s.intitule, style: Textes.subtitle.copyWith(color: c.ink)),
        Text(s.entreprise, style: context.corps.copyWith(color: c.ink2)),
        Text(periode(s.debut, s.fin), style: context.corps.copyWith(color: c.ink2)),
        if (texte(s.maitre['nom']).isNotEmpty) detail(tr('Maître de stage'), s.maitre['nom']),
      ]),
      Divider(color: c.line),
      if (note == null)
        Text(tr('Votre cotation s’affichera ici dès que votre établissement l’aura validée.'), style: Textes.caption.copyWith(color: c.ink3))
      else ...[
        Wrap(spacing: 12, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('\u2066${note20(note['total'])}/20\u2069', style: Textes.display.copyWith(color: c.ink)),
          Etiquette(tr(texte(note['mention'])), ton: (note['total'] as num) >= 10 ? Ton.ok : Ton.erreur),
        ]),
        for (final (k, nom, max) in criteres())
          MergeSemantics(child: Row(children: [Expanded(child: Text(nom, style: context.corps.copyWith(color: c.ink2))), const SizedBox(width: 12), Text('\u2066${note20((note['scores'] as Map?)?[k])}/$max\u2069', style: Textes.bodyStrong.copyWith(color: c.ink))])),
        if (reco.isNotEmpty) detail(tr('Recommandation'), reco),
        if (texte(avis['points_forts']).isNotEmpty) detail(tr('Points forts'), avis['points_forts']),
        if (texte(avis['axes']).isNotEmpty) detail(tr('Axes d’amélioration'), avis['axes']),
        if (texte(avis['commentaire']).isNotEmpty) Text(texte(avis['commentaire']), style: context.corps.copyWith(color: c.ink2)),
      ],
    ]);
  }
}
