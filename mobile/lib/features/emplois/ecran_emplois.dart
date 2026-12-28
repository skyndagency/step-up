import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'ecran_candidature.dart';
import 'ecran_offre.dart';
import 'emplois.dart';

/// Offres disponibles et candidatures de l'étudiant.
class EcranEmplois extends ConsumerStatefulWidget {
  const EcranEmplois({super.key});
  @override
  ConsumerState<EcranEmplois> createState() => _EcranEmploisState();
}

class _EcranEmploisState extends ConsumerState<EcranEmplois> {
  bool _mes = false;
  final _q = TextEditingController();
  String _contrat = '';
  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  void _ouvrir(Widget ecran) {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ecran));
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final vus = ref.watch(emploisProvider).value;
    return EcranCharge<Emplois>(
        etat: ref.watch(emploisProvider),
        titre: tr('Offres et candidatures'),
        retour: () => context.canPop() ? context.pop() : context.go(R.accueil),
        recharger: () => ref.refresh(emploisProvider.future),
        onglets: BandeOnglets(options: {'offres': tr('Offres ({n})', {'n': vus?.offres.length ?? 0}), 'mes': tr('Mes candidatures ({n})', {'n': vus?.candidatures.where((a) => !a.retiree).length ?? 0})}, valeur: _mes ? 'mes' : 'offres', change: (v) => setState(() => _mes = v == 'mes')),
        longue: true, enfants: (e) {
          final offres = e.offres;
          return [
            if (e.aCompleter > 0 && !_mes) Alerte(tr('La Coordination attend un complément : ouvrez « Mes candidatures ».'), ton: Ton.attente, icone: 'pen'),
            ..._mes ? _candidatures(e) : _offres(e, offres),
          ];
        });
  }

  List<Widget> _offres(Emplois e, List<Offre> toutes) {
    if (toutes.isEmpty) return [EtatVide(icone: 'bag', titre: tr('Aucune offre pour le moment'), texte: tr('Les nouvelles offres des entreprises partenaires s’affichent ici.'))];
    final types = contrats(), vues = filtrerOffres(toutes, contrat: _contrat, mots: _q.text);
    return [
      Champ(tr('Rechercher une offre'), controle: _q, indice: tr('Poste, entreprise, ville…'), icone: 'search', action: TextInputAction.search, change: (_) => setState(() {})),
      Filtres(options: {'': tr('Toutes'), for (final t in types.entries) if (t.key == _contrat || toutes.any((o) => o.contrat == t.key)) t.key: t.value}, valeur: _contrat, change: (v) => setState(() => _contrat = v)),
      if (vues.isEmpty) EtatVide(icone: 'search', titre: tr('Aucune offre trouvée'), texte: tr('Essayez un autre mot ou un autre type de contrat.')),
      for (final o in vues)
        _Carte(
            key: ValueKey(o.id),
            action: () => _ouvrir(EcranOffre(o.id)),
            etiquettes: [Etiquette(o.nomContrat), if (e.pour(o.id) case final a?) Etiquette(a.etat.libelle, ton: a.etat.ton)],
            titre: o.titre,
            texte: [o.entreprise, if (o.ville.isNotEmpty) o.ville].join(' · '),
            detail: o.limite.isEmpty ? '' : tr('Jusqu’au {x}', {'x': jour(lireDate(o.limite))})),
    ];
  }

  List<Widget> _candidatures(Emplois e) {
    if (e.candidatures.isEmpty) {
      return [EtatVide(icone: 'inbox', titre: tr('Vous n’avez pas encore postulé'), texte: tr('Choisissez une offre : son suivi s’affichera ici.'), action: Bouton(tr('Voir les offres'), petit: true, action: () => setState(() => _mes = false)))];
    }
    return [
      for (final a in e.candidatures)
        _Carte(
            key: ValueKey(a.id),
            action: () => _ouvrir(EcranCandidature(a.id)),
            etiquettes: [Etiquette(a.etat.libelle, ton: a.etat.ton)],
            titre: e.offre(a.offreId)?.titre ?? a.reference,
            texte: a.entreprise,
            detail: tr('{r} · envoyée le {x}', {'r': '\u2066${a.reference}\u2069', 'x': jour(lireDate(a.envoyeeLe))})),
    ];
  }
}

class _Carte extends StatelessWidget {
  const _Carte({super.key, required this.action, required this.etiquettes, required this.titre, required this.texte, required this.detail});
  final VoidCallback action;
  final List<Widget> etiquettes;
  final String titre, texte, detail;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
        button: true,
        child: Material(
            color: c.surface,
            shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: c.line)),
            child: InkWell(
                borderRadius: rayon,
                onTap: action,
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(children: [
                      Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Wrap(spacing: 8, runSpacing: 4, children: etiquettes),
                        const SizedBox(height: 8),
                        Text(titre, style: Textes.subtitle.copyWith(color: c.ink)),
                        Text(texte, style: context.corps.copyWith(color: c.ink2)),
                        if (detail.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(detail, style: Textes.caption.copyWith(color: c.ink3))),
                      ])),
                      const SizedBox(width: 8),
                      const Chevron(),
                    ])))));
  }
}
