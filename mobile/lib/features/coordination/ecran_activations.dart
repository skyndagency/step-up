import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reference.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'coordination.dart';
import 'ecran_activation.dart';

/// Demandes d'activation, regroupées par établissement ou par promotion.
class EcranActivations extends ConsumerStatefulWidget {
  const EcranActivations({super.key});
  @override
  ConsumerState<EcranActivations> createState() => _EcranActivationsState();
}

class _EcranActivationsState extends ConsumerState<EcranActivations> {
  final _q = TextEditingController();
  String _genre = '', _universite = '';
  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final c = context.c;
    return EcranCharge<Activations>(
        etat: ref.watch(activationsProvider),
        titre: tr('Demandes d’activation'),
        retour: () => context.canPop() ? context.pop() : context.go(R.coord),
        recharger: () => ref.refresh(activationsProvider.future),
        ecart: 12,
        enfants: (a) {
          bool garde(Demande d) => (_genre.isEmpty || d.genre == _genre) && (_universite.isEmpty || d.universite == _universite) && d.correspondants(_q.text).isNotEmpty;
          int nb(String g) => a.ouvertes.where((d) => d.genre == g).length;
          final ouvertes = a.ouvertes.where(garde).toList(), traitees = a.traitees.where(garde).toList(), universites = {for (final d in [...a.ouvertes, ...a.traitees]) d.universite}.toList()..sort(), filtre = _genre.isNotEmpty || _universite.isNotEmpty || _q.text.trim().isNotEmpty;
          return [
            Text(tr('Des étudiants signalent une université absente, un Département des stages sans représentant ou un CP pas encore enregistré.'), style: context.corps.copyWith(color: c.ink2)),
            Filtres(options: {'': tr('Toutes ({n})', {'n': a.ouvertes.length}), 'universite': tr('Universités ({n})', {'n': nb('universite')}), 'stage': tr('Stages ({n})', {'n': nb('stage')}), 'auditoire': tr('CP ({n})', {'n': nb('auditoire')})}, valeur: _genre, change: (v) => setState(() => _genre = v)),
            if (a.ouvertes.isNotEmpty || a.traitees.isNotEmpty) Champ(tr('Rechercher'), controle: _q, indice: tr('Nom, matricule, téléphone, université'), icone: 'search', action: TextInputAction.search, change: (_) => setState(() {})),
            if (universites.length > 1) ChampListe(tr('Université'), valeur: _universite.isEmpty ? tr('Toutes les universités') : _universite, choix: [Choix('', tr('Toutes les universités')), for (final x in universites) Choix(x, x)], change: (x) => setState(() => _universite = x.valeur)),
            if (ouvertes.isEmpty) EtatVide(icone: filtre ? 'search' : 'check', ton: filtre ? Ton.info : Ton.ok, titre: filtre ? tr('Aucun résultat') : tr('Tout est traité'), texte: filtre ? tr('Aucune demande ne correspond à votre recherche.') : tr('Aucune demande en cours.')),
            for (final d in ouvertes)
              Rangee(
                  key: ValueKey('${d.genre}/${d.cle}'),
                  icone: d.icone,
                  titre: d.libelle,
                  detail: [natureActivation(d.genre), tr('Étudiants : {n}', {'n': d.etudiants.length}), tr('Depuis le {d}', {'d': jour(d.depuis)})].join('\n'),
                  action: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranActivation(d.genre, d.cle)))),
            if (traitees.isNotEmpty) ...[
              TitrePartie(tr('Traitées récemment')),
              Bloc(enfants: [
                for (final d in traitees)
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d.libelle, style: Textes.bodyStrong.copyWith(color: c.ink)),
                    Text('${natureActivation(d.genre)} · ${jour(d.traiteeLe)}', style: Textes.caption.copyWith(color: c.ink3)),
                    if (d.note.isNotEmpty) Text(isole(d.note), style: context.corps.copyWith(color: c.ink2)),
                  ]),
              ]),
            ],
          ];
        });
  }
}
