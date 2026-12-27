import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/langue.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../emplois/ecran_candidature.dart';
import '../emplois/emplois.dart';
import 'carte_rdv.dart';
import 'rendez_vous.dart';

/// « Mes rendez-vous » : ceux à venir, puis les passés et annulés sur demande.
class EcranAgenda extends ConsumerStatefulWidget {
  const EcranAgenda({super.key});
  @override
  ConsumerState<EcranAgenda> createState() => _EcranAgendaState();
}

class _EcranAgendaState extends ConsumerState<EcranAgenda> {
  bool _anciens = false;
  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    return EcranCharge<Emplois>(
        etat: ref.watch(emploisProvider),
        titre: tr('Mes rendez-vous'),
        retour: () => context.canPop() ? context.pop() : context.go(R.accueil),
        recharger: () => ref.refresh(emploisProvider.future),
        enfants: (e) {
          final t = DateTime.now(), venir = [for (final r in e.rendezVous) if (r.aVenir(t)) r], anciens = [for (final r in e.rendezVous.reversed) if (!r.aVenir(t)) r];
          Widget carte(RendezVous r) => CarteRdv(r, suivi: e.candidature(r.candidatureId) == null ? null : () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranCandidature(r.candidatureId))));
          return [
            TitreEcran(tr('Entretiens et convocations'), texte: tr('Fixés par les entreprises qui étudient vos candidatures.')),
            if (venir.isEmpty) Bloc(enfants: [EtatVide(icone: 'clock', titre: tr('Aucun rendez-vous à venir'), texte: tr('Dès qu’une entreprise fixe un entretien, il s’affiche ici.'))]),
            for (final r in venir) carte(r),
            if (anciens.isNotEmpty) Bouton(_anciens ? tr('Masquer les rendez-vous passés ou annulés') : tr('Rendez-vous passés ou annulés ({n})', {'n': anciens.length}), genre: Genre.secondaire, action: () => setState(() => _anciens = !_anciens)),
            if (_anciens) for (final r in anciens) carte(r),
          ];
        });
  }
}
