import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/envoi.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'points.dart';

/// Titre d'une fiche et sa valeur en points.
class _Tete extends StatelessWidget {
  const _Tete(this.titre, this.valeur);
  final String titre, valeur;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [Etiquette(valeur), TitrePartie(isole(titre), petit: true)]);
}

Widget _petit(BuildContext context, String t) => Text(t, style: Textes.caption.copyWith(color: context.c.ink3));
Widget _corps(BuildContext context, String t) => Text(t, style: context.corps.copyWith(color: context.c.ink2));

/// Services rendus : l'étudiant s'inscrit, l'administration choisit, puis note le travail.
class Missions extends ConsumerWidget {
  const Missions(this.l, {super.key});
  final List<Mission> l;

  Future<void> _agir(BuildContext context, WidgetRef ref, Mission m, {bool retirer = false}) async {
    final api = ref.read(apiProvider), k = ProviderScope.containerOf(context, listen: false), chemin = '$cheminMissions${m.id}/participer/';
    try {
      await envoyer(() => retirer ? api.supprimer(chemin) : api.post(chemin), fait: () async => liste(await api.get(cheminMissions)).where((x) => nombre(x['id']) == m.id).any((x) => Mission(x).inscrit != retirer));
      if (context.mounted) dire(context, retirer ? tr('Inscription retirée') : tr('Vous êtes inscrit(e) à cette mission'));
    } on ErreurApi catch (e) {
      if (context.mounted) dire(context, messageErreur(e));
    }
    k.invalidate(missionsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
        _corps(context, tr('Services rendus. Inscrivez-vous : l’administration choisit les participants. À la fin, vos points dépendent de votre travail : absent 0, présence partielle la moitié, travail conforme 100 %, excellent 25 % de plus.')),
        if (l.isEmpty) EtatVide(icone: 'check', titre: tr('Aucune mission ouverte'), texte: tr('Vous serez prévenu(e) dès qu’une mission sera publiée.')),
        for (final m in l)
          Bloc(key: ValueKey('m${m.id}'), enfants: [
            _Tete(m.titre, pts(m.points)),
            if (m.lieuEtDates.isNotEmpty) _petit(context, m.lieuEtDates),
            if (m.description.isNotEmpty) _corps(context, m.description),
            if (m.etat case (final t, final ton)) Alerte(t, ton: ton),
            if (m.note.isNotEmpty) Recu([(nomNote(m.note), sens('${m.mesPoints > 0 ? '+' : ''}${m.mesPoints}'))]),
            if (m.ouverte && !m.inscrit) Bouton(tr('Je participe'), petit: true, action: () => _agir(context, ref, m)),
            if (m.monStatut == 'INSCRIT') Bouton(tr('Me retirer'), petit: true, genre: Genre.secondaire, action: () => _agir(context, ref, m, retirer: true)),
            if (!m.ouverte && !m.inscrit) _petit(context, tr('Inscriptions fermées')),
          ]),
      ]);
}

/// Événements où les points font baisser le prix d'entrée. Le tarif se choisit à l'entrée.
class EvenementsPayants extends StatelessWidget {
  const EvenementsPayants(this.solde, this.l, {super.key});
  final int solde;
  final List<Json> l;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
        _corps(context, tr('Formations, spectacles, sorties… Avec des points, vous payez moins d’argent. Le jour venu, présentez votre carte ou votre matricule à l’entrée et choisissez votre tarif.')),
        _Disponibles(solde),
        if (l.isEmpty) EtatVide(icone: 'ticket', titre: tr('Aucun événement payant'), texte: tr('Les prochains événements s’afficheront ici.')),
        for (final e in l)
          Bloc(key: ValueKey('e${e['id']}'), enfants: [
            TitrePartie(isole(texte(e['titre'])), petit: true),
            _petit(
                context,
                [
                  texte(e['lieu']),
                  if (lireDate(e['date_evt']) case final d?) jour(d),
                  if (nombre(e['places']) > 0) tr('{n} place(s), {m} déjà entrée(s)', {'n': e['places'], 'm': nombre(e['inscrits'])}),
                ].where((x) => x.isNotEmpty).join(' · ')),
            if (texte(e['description']).isNotEmpty) _corps(context, texte(e['description'])),
            if (e['participe'] == true)
              Alerte(tr('Vous avez participé.'), ton: Ton.ok)
            else if (e['ouvert'] != true)
              _petit(context, tr('Événement terminé.'))
            else
              for (final t in liste(e['tarifs'])) _Tarif(t),
          ]),
      ]);
}

class _Tarif extends StatelessWidget {
  const _Tarif(this.t);
  final Json t;
  @override
  Widget build(BuildContext context) {
    final c = context.c, p = nombre(t['points']), a = nombre(t['argent']), possible = t['possible'] == true, points = texte(t['code']) == 'POINTS';
    return MergeSemantics(
        child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: possible && points ? c.wash : c.surfaceMuted, borderRadius: rayon),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text([if (a > 0 || !points) francs(a), if (points) pts(p)].join(' + '), style: Textes.bodyStrong.copyWith(color: possible ? c.ink : c.ink3)),
              Text(!points ? tr('sans points') : possible ? tr('avec vos points') : tr('il vous manque {n} point(s)', {'n': nombre(t['manque'])}), style: Textes.caption.copyWith(color: possible ? c.ink2 : c.err)),
            ])));
  }
}

class _Disponibles extends StatelessWidget {
  const _Disponibles(this.n);
  final int n;
  @override
  Widget build(BuildContext context) => Recu([(tr('Vos points disponibles'), '$n')]);
}

/// Emplois, recrutements et stages : postuler met des points en réserve, rendus si l'on n'est pas retenu.
class Opportunites extends ConsumerWidget {
  const Opportunites(this.solde, this.l, {super.key});
  final int solde;
  final List<Opportunite> l;

  Future<void> _agir(BuildContext context, WidgetRef ref, Opportunite o, {bool retirer = false}) async {
    if (retirer) {
      if (!await confirmer(context, titre: tr('Retirer ma candidature ?'), texte: tr('Les points en réserve vous sont rendus.'), oui: tr('Retirer'))) return;
    } else if (o.mise > 0 && !await confirmer(context, titre: tr('Postuler ?'), texte: tr('{n} point(s) sont mis en réserve. Retenu(e) : ils sont utilisés. Non retenu(e) : ils vous sont rendus.', {'n': o.mise}), oui: tr('Postuler'))) {
      return;
    }
    if (!context.mounted) return;
    final api = ref.read(apiProvider), k = ProviderScope.containerOf(context, listen: false), chemin = '$cheminOpportunites${o.id}/postuler/';
    try {
      await envoyer(() => retirer ? api.supprimer(chemin) : api.post(chemin),
          fait: () async => liste(objet(await api.get(cheminOpportunites))['opportunites']).where((x) => nombre(x['id']) == o.id).any((x) => Opportunite(x).candidature.isNotEmpty != retirer));
      if (context.mounted) dire(context, retirer ? tr('Candidature retirée') : tr('Candidature envoyée'));
    } on ErreurApi catch (e) {
      if (context.mounted) dire(context, messageErreur(e));
    }
    k.invalidate(opportunitesProvider);
    k.invalidate(pointsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
        _corps(context, tr('Emplois, recrutements et stages chez nos partenaires. Chaque opportunité demande un minimum de points. Si vous n’êtes pas retenu(e), les points mis en réserve vous sont rendus.')),
        _Disponibles(solde),
        if (l.isEmpty) EtatVide(icone: 'bag', titre: tr('Aucune opportunité'), texte: tr('Vous serez prévenu(e) dès qu’une opportunité sera publiée.')),
        for (final o in l)
          Bloc(key: ValueKey('o${o.id}'), enfants: [
            _Tete(o.titre, o.genre),
            if (o.detail.isNotEmpty) _petit(context, o.detail),
            if (o.description.isNotEmpty) _corps(context, o.description),
            Recu([(tr('Minimum demandé'), pts(o.seuil)), if (o.mise > 0) (tr('Mis en réserve en postulant'), pts(o.mise))]),
            if (o.etat case (final t, final ton)) Alerte(t, ton: ton),
            if (o.candidature == 'EN_COURS') Bouton(tr('Retirer ma candidature'), petit: true, genre: Genre.secondaire, action: () => _agir(context, ref, o, retirer: true)),
            if (o.candidature.isEmpty)
              if (!o.ouverte) _petit(context, tr('Candidatures fermées')) else if (o.accessible) Bouton(tr('Postuler'), petit: true, action: () => _agir(context, ref, o)) else Alerte(tr('Il vous manque {n} point(s)', {'n': o.manque}), ton: Ton.attente, icone: 'lock'),
          ]),
      ]);
}
