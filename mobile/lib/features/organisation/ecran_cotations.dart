import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../points/gestion/gestion.dart' show corpsTexte, petitTexte;
import '../stage/ecran_stage.dart' show note20;
import '../stage/stage.dart';
import 'ecran_note.dart';
import 'ecran_stagiaires.dart' show CarteStage;
import 'organisation.dart';

/// Stages et cotations de l'établissement : à valider, rectifications, tous les stages.
class EcranCotations extends ConsumerStatefulWidget {
  const EcranCotations({super.key, this.onglet = false});
  final bool onglet;
  @override
  ConsumerState<EcranCotations> createState() => _EcranCotationsState();
}

class _EcranCotationsState extends ConsumerState<EcranCotations> {
  static const _pas = 25;
  final _q = TextEditingController();
  String _vue = 'v';
  int _montres = _pas;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _tout(List<StageSuivi> l) async {
    if (!await confirmer(context, titre: tr('Valider les cotations affichées ? ({n})', {'n': l.length}), texte: tr('Chaque étudiant reçoit sa note. Vérifiez d’abord celles qui vous surprennent.'), oui: tr('Tout valider')) || !mounted) return;
    await agirStage(context, ref, 'valider', {'ids': [for (final s in l) s.id], 'note': ''}, resultat: (r) => tr('Cotations validées : {n}', {'n': nombre(r['n'])}));
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider), etat = ref.watch(stageProvider);
    if (u == null) return const Scaffold();
    final recus = stagesDe(etat.value ?? EtatStage(const {}), 'received'), demandes = [for (final r in liste(etat.value?.j['rectifications'])) if (r['status'] == 'en_attente') r], attente = [for (final s in recus) if (s.aValider) s];
    String n(String t, int n) => n == 0 ? t : '$t ($n)';
    return EcranCharge<EtatStage>(
        etat: etat,
        titre: tr('Stages et cotations'),
        ecart: 12,
        onglets: BandeOnglets(options: {'v': n(tr('À valider'), attente.length), 'r': n(tr('Rectifications'), demandes.length), 't': tr('Tous')}, valeur: _vue, change: (v) => setState(() {
              _vue = v;
              _montres = _pas;
            })),
        retour: widget.onglet ? null : () => context.canPop() ? context.pop() : context.go(R.pro),
        recharger: () => ref.refresh(stageProvider.future),
        enfants: (e) {
          if (_vue == 'r') {
            return [
              if (demandes.isEmpty) EtatVide(icone: 'pen', titre: tr('Aucune rectification à traiter'), texte: tr('Quand une entreprise veut corriger une note déjà transmise, sa demande arrive ici.')),
              for (final r in demandes) CarteRectification(r, key: ValueKey(r['id']), ouvrir: u.peut('uni.cot.rectif'), nom: texte(objet(objet(r['internship'])['student'])['name'])),
            ];
          }
          final mots = normaliser(_q.text).split(' '), base = _vue == 'v' ? attente : stagesDe(e, 'ongoing'), l = [for (final s in base) if (mots.every(s.recherche.contains)) s];
          // Une note dont l'entreprise demande la correction se tranche une par une.
          final sures = [for (final s in l) if (s.rectification == null) s];
          final notes = [for (final s in l) if (s.note['total'] is num) (s.note['total'] as num).toDouble()];
          return [
            if (base.isNotEmpty) Champ(tr('Rechercher'), controle: _q, icone: 'search', indice: tr('Étudiant, entreprise ou stage'), action: TextInputAction.search, change: (_) => setState(() => _montres = _pas)),
            if (_vue == 't' && notes.isNotEmpty) petitTexte(context, tr('Stages : {n} · notés : {k} · moyenne : {m}/20', {'n': l.length, 'k': notes.length, 'm': note20((notes.reduce((a, b) => a + b) / notes.length * 10).round() / 10)})),
            if (_vue == 'v' && sures.length > 1 && u.peut('uni.cot.validate')) Bouton(tr('Valider les {n} cotations', {'n': sures.length}), icone: 'check', genre: Genre.secondaire, action: () => _tout(sures)),
            if (l.isEmpty) EtatVide(icone: 'check', ton: Ton.ok, titre: base.isEmpty ? (_vue == 'v' ? tr('Aucune cotation à valider') : tr('Aucun stage pour l’instant')) : tr('Aucun résultat'), texte: _vue == 'v' ? tr('Les notes envoyées par les entreprises arrivent ici.') : tr('Les stages de vos étudiants s’affichent ici dès qu’une entreprise les accueille.')),
            for (final s in l.take(_montres)) CarteStage(s, ecole: true),
            if (l.length > _montres) Bouton(tr('Afficher la suite'), genre: Genre.secondaire, action: () => setState(() => _montres += _pas)),
            if (_vue == 'v' && l.isNotEmpty) corpsTexte(context, tr('Touchez une cotation pour voir le détail avant de valider.')),
          ];
        });
  }
}
