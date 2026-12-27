import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../agenda/carte_rdv.dart';
import 'ecran_postuler.dart';
import 'emplois.dart';

/// Suivi d'une candidature : étapes, complément demandé, rendez-vous, historique, retrait.
class EcranCandidature extends ConsumerWidget {
  const EcranCandidature(this.id, {super.key});
  final String id;

  Future<void> _retirer(BuildContext context, WidgetRef ref, Candidature a) async {
    if (!await confirmer(context, titre: tr('Retirer cette candidature ?'), texte: tr('La Coordination et l’entreprise ne pourront plus la traiter. Vous pourrez postuler à nouveau.'), oui: tr('Retirer'), danger: true)) return;
    if (!context.mounted) return;
    final api = ref.read(apiProvider), boite = ProviderScope.containerOf(context, listen: false);
    try {
      await api.post('/jobs/candidatures/${a.srv}/', {'action': 'withdraw'});
      if (context.mounted) dire(context, tr('Candidature retirée'));
    } on ErreurApi catch (e) {
      if (context.mounted) dire(context, messageErreur(e));
    }
    boite.invalidate(emploisProvider); // même après une coupure : le serveur a pu enregistrer le retrait
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => EcranCharge<Emplois>(
      etat: ref.watch(emploisProvider),
      titre: tr('Ma candidature'),
      retour: () => Navigator.pop(context),
      recharger: () => ref.refresh(emploisProvider.future),
      enfants: (e) {
        final a = e.candidature(id);
        if (a == null) return [EtatVide(icone: 'inbox', titre: tr('Candidature introuvable'), texte: tr('Tirez vers le bas pour actualiser.'))];
        final c = context.c, s = a.etat, o = e.offre(a.offreId), rdv = e.rendezVousDe(a), recap = texte(a.entretien['recap']);
        return [
          Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
            Etiquette(s.libelle, ton: s.ton),
            Semantics(header: true, child: Text(o?.titre ?? a.reference, style: Textes.titleLg.copyWith(color: c.ink))),
            Text([a.entreprise, ?o?.nomContrat].join(' · '), style: context.corps.copyWith(color: c.ink2)),
            Text(tr('{r} · envoyée le {x}', {'r': '\u2066${a.reference}\u2069', 'x': jour(lireDate(a.envoyeeLe))}), style: Textes.caption.copyWith(color: c.ink3)),
          ]),
          if (a.cloturee) Alerte(tr('Une autre entreprise a validé votre stage académique : cette candidature est close.')),
          if (a.retiree && !a.cloturee) Alerte(tr('Vous avez retiré cette candidature. Vous pouvez postuler à nouveau si l’offre est ouverte.')),
          if (a.aCompleter) Alerte(a.motif.isEmpty ? tr('La Coordination vous demande un complément.') : tr('La Coordination vous demande un complément : {x}', {'x': a.motif}), ton: Ton.attente, icone: 'pen'),
          if (!a.retiree && a.verification == 'refusee') Alerte(a.motif.isEmpty ? tr('Candidature non transmise à l’entreprise.') : tr('Candidature non transmise : {x}', {'x': a.motif}), ton: Ton.erreur),
          if (!a.retiree && a.suivi == 'retenue') Alerte(tr('Félicitations ! {x} a retenu votre candidature. La Coordination vous contacte pour la convention.', {'x': a.entreprise}), ton: Ton.ok),
          if (!a.retiree && a.suivi == 'non_retenue') Alerte(tr('L’entreprise n’a pas retenu votre candidature. Continuez : d’autres offres vous attendent.'), ton: Ton.erreur),
          if (rdv != null)
            CarteRdv(rdv)
          else if (!a.retiree && const {'entretien', 'retenue'}.contains(a.suivi) && recap.isNotEmpty)
            Bloc(accent: true, enfants: [TitrePartie(a.entretien['kind'] == 'convocation' ? tr('Convocation') : tr('Entretien'), petit: true), Text(recap, style: context.corps.copyWith(color: c.ink2))]),
          if (!a.retiree)
            Bloc(enfants: [
              TitrePartie(tr('Étapes'), petit: true),
              for (final (i, n) in etapesCandidature().indexed) LigneEtape(i + 1, n, fait: i < s.etape || i == s.etape && s.etape == 5 && !s.echec, ici: i == s.etape, echec: i == s.etape && s.echec),
            ]),
          if (a.codeStage.isNotEmpty) Recu([(tr('Code de stage'), a.codeStage)], mono: {tr('Code de stage')}),
          if (a.historique.isNotEmpty) Historique(a.historique, auteurs: true),
          if (a.lettre.isNotEmpty) Bloc(enfants: [TitrePartie(tr('Ma lettre de motivation'), petit: true), Text(a.lettre, style: context.corps.copyWith(color: c.ink2))]),
          if (a.retirable) Bouton(tr('Retirer ma candidature'), genre: Genre.discret, action: () => _retirer(context, ref, a)),
        ];
      },
      pied: (e) {
        final a = e.candidature(id), o = a == null ? null : e.offre(a.offreId);
        if (a == null || o == null || !a.aCompleter) return const [];
        return [Bouton(tr('Compléter et renvoyer'), icone: 'pen', action: () {
          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranPostuler(o, complement: a)));
        })];
      });
}
