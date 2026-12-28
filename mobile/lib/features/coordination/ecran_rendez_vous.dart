import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../agenda/carte_rdv.dart';
import '../agenda/rendez_vous.dart';
import '../agenda/vue_mois.dart';
import '../emplois/emplois.dart';
import '../points/gestion/gestion.dart' show agir;
import 'ecran_examen.dart';
import 'motif.dart';

/// Tous les rendez-vous fixés par les entreprises, vus par la Coordination.
class EcranRendezVous extends ConsumerStatefulWidget {
  const EcranRendezVous({super.key});
  @override
  ConsumerState<EcranRendezVous> createState() => _EcranRendezVousState();
}

class _EcranRendezVousState extends ConsumerState<EcranRendezVous> {
  static const _pas = 25;
  final _q = TextEditingController();
  bool _anciens = false, _mois = false;
  int _montres = _pas;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _annuler(RendezVous r) async {
    final motif = await demanderMotif(context,
        titre: tr('Annuler ce rendez-vous ?'), texte: tr('Le candidat est prévenu dans sa messagerie STEP-Up.'), modeles: [tr('L’entreprise n’est plus disponible à cette date.'), tr('Le candidat n’est plus disponible à cette date.')], oui: tr('Annuler le rendez-vous'));
    if (motif == null || !mounted) return;
    await agir(context, ref, (api) => api.post('/jobs/rendez-vous/${r.numero}/annuler/', {'motif': motif}),
        dit: tr('Rendez-vous annulé : le candidat est prévenu.'), fait: (api) async => liste(objet(await api.get('/jobs/sync/'))['appointments']).any((x) => x['srv'] == r.numero && x['status'] == 'annule'));
    ref.invalidate(emploisProvider);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider);
    if (u == null) return const Scaffold();
    return EcranCharge<Emplois>(
        etat: ref.watch(emploisProvider),
        titre: tr('Rendez-vous'),
        ecart: 12,
        onglets: BandeOnglets(options: {'a': tr('À venir'), 'm': tr('Calendrier'), 'b': tr('Passés ou annulés')}, valeur: _mois ? 'm' : _anciens ? 'b' : 'a', change: (v) => setState(() {
              _mois = v == 'm';
              _anciens = v == 'b';
              _montres = _pas;
            })),
        retour: () => context.canPop() ? context.pop() : context.go(R.coord),
        recharger: () => ref.refresh(emploisProvider.future),
        enfants: (e) {
          final t = DateTime.now(), mots = normaliser(_q.text).split(' ');
          final tous = _anciens ? [for (final r in e.rendezVous.reversed) if (!r.aVenir(t)) r] : [for (final r in e.rendezVous) if (r.aVenir(t)) r];
          final l = [for (final r in tous) if (mots.every(normaliser('${r.etudiant} ${r.entreprise} ${r.offre} ${r.reference} ${jourComplet(r.debut)}').contains)) r];
          Widget carte(RendezVous r) => CarteRdv(r,
              key: ValueKey(r.id),
              coordination: true,
              suivi: u.peut('coord.cand.view') ? () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranExamen(r.candidatureId))) : null,
              annuler: u.peut('coord.agenda.manage') && r.aVenir(t) ? () => _annuler(r) : null);
          return [
            TitreEcran(tr('Agenda des rendez-vous'), texte: tr('Tous les rendez-vous planifiés par les entreprises.')),
            if (_mois) VueMois(e.rendezVous, carte: carte) else ...[
            if (tous.isNotEmpty) Champ(tr('Rechercher un rendez-vous'), controle: _q, indice: tr('Candidat, entreprise, offre, date'), icone: 'search', action: TextInputAction.search, change: (_) => setState(() => _montres = _pas)),
            if (l.isEmpty)
              EtatVide(icone: 'clock', titre: tous.isNotEmpty ? tr('Aucun résultat') : _anciens ? tr('Aucun rendez-vous passé') : tr('Aucun rendez-vous à venir'), texte: tous.isNotEmpty ? tr('Essayez un autre mot.') : tr('Les entretiens et convocations fixés par les entreprises s’affichent ici.')),
            for (final r in l.take(_montres))
              carte(r),
            if (l.length > _montres) Bouton(tr('Afficher la suite'), genre: Genre.secondaire, action: () => setState(() => _montres += _pas)),
            ],
          ];
        });
  }
}
