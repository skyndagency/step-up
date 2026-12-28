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
import 'vue_mois.dart';

/// « Mes rendez-vous » : ceux à venir, puis les passés et annulés sur demande.
class EcranAgenda extends ConsumerStatefulWidget {
  const EcranAgenda({super.key});
  @override
  ConsumerState<EcranAgenda> createState() => _EcranAgendaState();
}

class _EcranAgendaState extends ConsumerState<EcranAgenda> {
  bool _anciens = false, _mois = false;
  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    return EcranCharge<Emplois>(
        etat: ref.watch(emploisProvider),
        titre: tr('Mes rendez-vous'),
        onglets: BandeOnglets(options: {'a': tr('À venir'), 'm': tr('Calendrier'), 'b': tr('Passés ou annulés')}, valeur: _mois ? 'm' : _anciens ? 'b' : 'a', change: (v) => setState(() {
              _mois = v == 'm';
              _anciens = v == 'b';
            })),
        retour: () => context.canPop() ? context.pop() : context.go(R.accueil),
        recharger: () => ref.refresh(emploisProvider.future),
        enfants: (e) {
          final t = DateTime.now(), venir = [for (final r in e.rendezVous) if (r.aVenir(t)) r], anciens = [for (final r in e.rendezVous.reversed) if (!r.aVenir(t)) r];
          Widget carte(RendezVous r) => CarteRdv(r, suivi: e.candidature(r.candidatureId) == null ? null : () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranCandidature(r.candidatureId))));
          return [
            TitreEcran(tr('Entretiens et convocations'), texte: tr('Fixés par les entreprises qui étudient vos candidatures.')),
            if (_mois) VueMois(e.rendezVous, carte: carte) else if (_anciens ? anciens.isEmpty : venir.isEmpty)
              EtatVide(icone: 'clock', titre: _anciens ? tr('Aucun rendez-vous passé') : tr('Aucun rendez-vous à venir'), texte: _anciens ? tr('Vos entretiens passés ou annulés resteront ici.') : tr('Dès qu’une entreprise fixe un entretien, il s’affiche ici.')),
            if (!_mois) for (final r in _anciens ? anciens : venir) carte(r),
          ];
        });
  }
}
