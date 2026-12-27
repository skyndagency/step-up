import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reference.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'coordination.dart';
import 'ecran_inscription.dart';

/// Inscriptions étudiantes : en attente, refusées, validées ; recherche et validation par lot.
class EcranInscriptions extends ConsumerStatefulWidget {
  const EcranInscriptions({super.key});
  @override
  ConsumerState<EcranInscriptions> createState() => _EcranInscriptionsState();
}

class _EcranInscriptionsState extends ConsumerState<EcranInscriptions> {
  static const _pas = 25;
  final _q = TextEditingController();
  final _choix = <int>{};
  Timer? _pause;
  Recherche _r = enAttente;
  int _montrees = _pas;
  bool _envoi = false;

  @override
  void dispose() {
    _pause?.cancel();
    _q.dispose();
    super.dispose();
  }

  void _chercher(Recherche r) => setState(() {
        _r = r;
        _choix.clear();
        _montrees = _pas;
      });

  void _frappe(String v) {
    _pause?.cancel();
    _pause = Timer(const Duration(milliseconds: 400), () => _chercher((statut: _r.statut, q: v.trim())));
  }

  Future<void> _recharger() => ref.refresh(inscriptionsProvider(_r).future);

  Future<void> _lot(List<int> ids) async {
    if (!await confirmer(context, titre: tr('Accepter {n} inscriptions ?', {'n': ids.length}), texte: tr('Chaque étudiant reçoit son matricule STEP-Up et il est prévenu. Un matricule attribué ne se retire pas.'), oui: tr('Accepter la sélection')) || !mounted) return;
    final k = ProviderScope.containerOf(context, listen: false);
    setState(() => _envoi = true);
    try {
      final n = await accepterLot(ref.read(apiProvider), ids);
      if (mounted) dire(context, tr('Inscriptions validées : {n}. Les matricules sont attribués.', {'n': n}));
    } catch (e) {
      if (mounted) dire(context, messageErreur(e));
    } finally {
      k.invalidate(inscriptionsProvider);
      if (mounted) {
        setState(() {
          _choix.clear();
          _envoi = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider);
    if (u == null) return const Scaffold();
    final etat = ref.watch(inscriptionsProvider(_r)), listes = ref.watch(referenceProvider).value, c = context.c;
    // Le nombre de chaque onglet vient de la dernière réponse connue.
    final n = etat.value ?? ref.watch(inscriptionsProvider(enAttente)).value;
    final attente = _r.statut == 'attente', decide = attente && u.peut('coord.insc.validate');
    final vus = (etat.value?.liste_ ?? const <Inscrit>[]).take(_montrees).toList(), choisis = [for (final x in vus) if (_choix.contains(x.id)) x.id];
    return AbsorbPointer(
        absorbing: _envoi,
        child: Ecran(
            barre: Barre(tr('Inscriptions étudiantes'), retour: () => context.canPop() ? context.pop() : context.go(R.coord)),
            ecart: 12,
            rafraichir: () async {
              try {
                await _recharger();
              } catch (e) {
                if (context.mounted) dire(context, messageErreur(e));
              }
            },
            pied: [if (choisis.isNotEmpty) Bouton(tr('Accepter la sélection ({n})', {'n': choisis.length}), icone: 'check', action: () => _lot(choisis))],
            enfants: [
              Filtres(
                  options: {'attente': n == null ? tr('En attente') : tr('En attente ({n})', {'n': n.attente}), 'refusee': n == null ? tr('Refusées') : tr('Refusées ({n})', {'n': n.refusees}), 'validee': tr('Validées')},
                  valeur: _r.statut,
                  change: (v) => _chercher((statut: v, q: _q.text.trim()))),
              Champ(tr('Rechercher un étudiant'), controle: _q, indice: tr('Nom, matricule, e-mail, université'), icone: 'search', action: TextInputAction.search, change: _frappe),
              ...partie(etat, recharger: _recharger, (l) => [
                    if (l.liste_.isEmpty)
                      EtatVide(
                          icone: attente && _r.q.isEmpty ? 'check' : 'users',
                          ton: attente && _r.q.isEmpty ? Ton.ok : Ton.info,
                          titre: _r.q.isNotEmpty ? tr('Aucun résultat') : attente ? tr('Tout est traité') : tr('Aucune inscription'),
                          texte: _r.q.isNotEmpty ? tr('Aucun étudiant ne correspond dans cette liste. Essayez un autre onglet.') : attente ? tr('Aucune inscription en attente.') : tr('Cette liste est vide.')),
                    if (decide && vus.length > 1)
                      Coche(tr('Tout sélectionner ({n})', {'n': vus.length}), valeur: choisis.length == vus.length, change: (v) => setState(() => v ? _choix.addAll(vus.map((x) => x.id)) : _choix.clear())),
                    for (final x in vus)
                      Material(
                          key: ValueKey(x.id),
                          color: _choix.contains(x.id) ? c.wash : c.surface,
                          shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: _choix.contains(x.id) ? c.brandIndigo : c.line)),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            if (decide) Semantics(label: tr('Sélectionner {x}', {'x': x.nom}), child: Checkbox(value: _choix.contains(x.id), activeColor: c.brandIndigo, checkColor: c.onBrand, side: BorderSide(color: c.lineControl, width: 1.5), onChanged: (v) => setState(() => v! ? _choix.add(x.id) : _choix.remove(x.id)))),
                            Expanded(
                                child: Semantics(
                                    button: true,
                                    child: InkWell(
                                        borderRadius: rayon,
                                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranInscription(x))),
                                        child: Padding(
                                            padding: EdgeInsetsDirectional.fromSTEB(decide ? 0 : 12, 12, 12, 12),
                                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                                              Text(x.nom, style: Textes.bodyStrong.copyWith(color: c.ink)),
                                              if (x.matricule.isNotEmpty) Text(x.matricule, textDirection: TextDirection.ltr, style: Textes.matricule.copyWith(fontSize: 13, letterSpacing: .3, color: c.ink2)),
                                              Text(x.universite.isEmpty ? tr('Établissement non renseigné') : x.universite, style: context.corps.copyWith(color: c.ink2)),
                                              if (x.etudes(listes).isNotEmpty) Text(x.etudes(listes), style: Textes.caption.copyWith(color: c.ink3)),
                                              Text(attente ? tr('Inscrit le {d}', {'d': jour(x.inscritLe)}) : tr('Traitée le {d}', {'d': jour(x.traiteLe ?? x.inscritLe)}), style: Textes.caption.copyWith(color: c.ink3)),
                                              if (_r.statut == 'refusee' && x.motif.isNotEmpty) Text(tr('Motif : {x}', {'x': isole(x.motif)}), style: Textes.caption.copyWith(color: c.err)),
                                              if (!x.profilComplet) Etiquette(tr('Profil à compléter'), ton: Ton.attente),
                                            ]))))),
                          ])),
                    if (l.liste_.length > vus.length) Bouton(tr('Afficher la suite'), genre: Genre.secondaire, action: () => setState(() => _montrees += _pas)),
                    if (l.liste_.length >= 300 && l.liste_.length == vus.length) Text(tr('Les 300 premiers résultats sont affichés. Précisez la recherche pour en voir d’autres.'), style: Textes.caption.copyWith(color: c.ink3)),
                  ]),
            ]));
  }
}
