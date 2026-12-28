import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/modeles.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../points/gestion/gestion.dart' show corpsTexte, joint, ouvrirPage, petitTexte;
import '../stage/ecran_stage.dart' show note20;
import '../stage/stage.dart';
import 'ecran_note.dart';
import 'ecran_stagiaires.dart' show CarteStage;
import 'organisation.dart';

/// Lignes d'un tableau CSV. Une cellule qui commence comme une formule est neutralisée pour Excel.
String tableauCsv(List<List<String>> lignes) => lignes.map((l) => l.map((c) => '"${(RegExp(r'^[=+\-@\t\r]').hasMatch(c) ? "'$c" : c).replaceAll('"', '""')}"').join(';')).join('\r\n');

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

  static Etiquette _etatRectification(String s) => switch (s) {
        'approuvee' => Etiquette(tr('Acceptée, note rouverte'), ton: Ton.info),
        'appliquee' => Etiquette(tr('Note corrigée'), ton: Ton.ok),
        'expiree' => Etiquette(tr('Délai dépassé'), ton: Ton.attente),
        _ => Etiquette(tr('Refusée'), ton: Ton.erreur),
      };

  Widget _lot(BuildContext context, Utilisateur u, Json b, List<StageSuivi> l) {
    final reste = [for (final s in l) if (s.aValider && s.rectification == null) s], faites = l.where((s) => s.validee).length;
    return Bloc(key: ValueKey(b['id']), ecart: 6, enfants: [
      TitrePartie(isole(texte(b['entreprise'])), petit: true),
      corpsTexte(context, joint([sens(texte(b['ref'])), tr('validées : {a} sur {b}', {'a': faites, 'b': l.length})])),
      petitTexte(context, joint([moment(b['sent_at']), isole(texte(b['sent_by']))])),
      for (final s in l) Rangee(icone: s.validee ? 'check' : 'pen', titre: s.nom, detail: joint(['\u2066${note20(s.note['total'])}/20\u2069', s.etat.$1]), action: () => ouvrirPage(context, EcranStageSuivi(s.id))),
      if (reste.isNotEmpty && u.peut('uni.cot.validate')) Bouton(tr('Valider le lot ({n})', {'n': reste.length}), icone: 'check', petit: true, action: () => _tout(reste)),
    ]);
  }

  /// Tableau à ouvrir dans Excel, avec les colonnes de celui du site.
  Future<void> _exporter(List<StageSuivi> l) async {
    final lignes = [
      ['Étudiant', 'Filière', 'Entreprise', 'Stage', 'Début', 'Fin', 'Lot', 'Savoir-être /8', 'Compétences /8', 'Initiative /4', 'Total /20', 'Mention', 'Recommandation', 'Statut', 'Validée le'],
      for (final s in l)
        [s.nom, texte(s.etudiant['filiere']), s.entreprise, s.intitule, s.debut, s.fin, texte(s.lot['ref']), for (final k in const ['savoir_etre', 'competences', 'initiative']) texte(objet(s.note['scores'])[k]), texte(s.note['total']), texte(s.note['mention']), nomRecommandation(texte(s.note['recommandation'])), s.validee ? 'Validée' : s.statut == 'unlocked' ? 'En rectification' : 'À valider', texte(objet(s.note['univ'])['validated_at'])],
    ];
    try {
      await SharePlus.instance.share(ShareParams(files: [XFile.fromData(utf8.encode('\ufeff${tableauCsv(lignes)}'), mimeType: 'text/csv')], fileNameOverrides: ['stepup-cotations.csv']));
    } catch (_) {
      if (mounted) dire(context, tr('Le partage n’a pas abouti.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider), etat = ref.watch(stageProvider);
    if (u == null) return const Scaffold();
    final recus = stagesDe(etat.value ?? EtatStage(const {}), 'received'), demandes = [for (final r in liste(etat.value?.j['rectifications'])) if (r['status'] == 'en_attente') r], attente = [for (final s in recus) if (s.aValider) s];
    final tranchees = [for (final r in liste(etat.value?.j['rectifications'])) if (r['status'] != 'en_attente') r];
    String n(String t, int n) => n == 0 ? t : '$t ($n)';
    return EcranCharge<EtatStage>(
        etat: etat,
        titre: tr('Stages et cotations'),
        ecart: 12,
        onglets: BandeOnglets(options: {'v': n(tr('À valider'), attente.length), 'l': tr('Lots reçus'), 'r': n(tr('Rectifications'), demandes.length), 't': tr('Tous')}, valeur: _vue, change: (v) => setState(() {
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
              if (tranchees.isNotEmpty) TitrePartie(tr('Déjà traitées')),
              for (final r in tranchees.take(_montres))
                Bloc(key: ValueKey(r['id']), ecart: 6, enfants: [
                  Align(alignment: AlignmentDirectional.centerStart, child: _etatRectification(texte(r['status']))),
                  TitrePartie(texte(objet(objet(r['internship'])['student'])['name']), petit: true),
                  corpsTexte(context, joint([texte(objet(objet(r['internship'])['entreprise'])['name']), '\u2066${note20(objet(r['current'])['total'])}/20 → ${note20(objet(r['proposed'])['total'])}/20\u2069'])),
                  if (texte(r['decision_note']).isNotEmpty) corpsTexte(context, isole(texte(r['decision_note']))),
                  petitTexte(context, joint([isole(texte(r['decided_by'])), if (r['decided_at'] != null) moment(r['decided_at'])])),
                ]),
              if (tranchees.length > _montres) Bouton(tr('Afficher la suite'), genre: Genre.secondaire, action: () => setState(() => _montres += _pas)),
            ];
          }
          if (_vue == 'l') {
            final lots = liste(e.j['batches']), parId = {for (final s in recus) s.id: s};
            return [
              if (lots.isEmpty) EtatVide(icone: 'inbox', titre: tr('Aucun lot reçu'), texte: tr('Un lot regroupe les cotations qu’une entreprise envoie en une fois.')),
              for (final b in lots.take(_montres)) _lot(context, u, b, [for (final id in b['internship_ids'] as List? ?? const []) ?parId['$id']]),
              if (lots.length > _montres) Bouton(tr('Afficher la suite'), genre: Genre.secondaire, action: () => setState(() => _montres += _pas)),
            ];
          }
          final mots = normaliser(_q.text).split(' '), base = _vue == 'v' ? attente : stagesDe(e, 'ongoing'), l = [for (final s in base) if (mots.every(s.recherche.contains)) s];
          // Une note dont l'entreprise demande la correction se tranche une par une.
          final sures = [for (final s in l) if (s.rectification == null) s];
          final notes = [for (final s in l) if (s.note['total'] is num) (s.note['total'] as num).toDouble()];
          return [
            if (base.isNotEmpty) Champ(tr('Rechercher'), controle: _q, icone: 'search', indice: tr('Étudiant, entreprise ou stage'), action: TextInputAction.search, change: (_) => setState(() => _montres = _pas)),
            if (_vue == 't' && notes.isNotEmpty) petitTexte(context, tr('Stages : {n} · notés : {k} · moyenne : {m}/20', {'n': l.length, 'k': notes.length, 'm': note20((notes.reduce((a, b) => a + b) / notes.length * 10).round() / 10)})),
            if (_vue == 't' && notes.isNotEmpty) Bouton(tr('Exporter les cotations (Excel)'), icone: 'dl', petit: true, genre: Genre.secondaire, action: () => _exporter([for (final s in l) if (recus.any((r) => r.id == s.id)) s])),
            if (_vue == 'v' && sures.length > 1 && u.peut('uni.cot.validate')) Bouton(tr('Valider les {n} cotations', {'n': sures.length}), icone: 'check', genre: Genre.secondaire, action: () => _tout(sures)),
            if (l.isEmpty) EtatVide(icone: 'check', ton: Ton.ok, titre: base.isEmpty ? (_vue == 'v' ? tr('Aucune cotation à valider') : tr('Aucun stage pour l’instant')) : tr('Aucun résultat'), texte: _vue == 'v' ? tr('Les notes envoyées par les entreprises arrivent ici.') : tr('Les stages de vos étudiants s’affichent ici dès qu’une entreprise les accueille.')),
            for (final s in l.take(_montres)) CarteStage(s, ecole: true),
            if (l.length > _montres) Bouton(tr('Afficher la suite'), genre: Genre.secondaire, action: () => setState(() => _montres += _pas)),
            if (_vue == 'v' && l.isNotEmpty) corpsTexte(context, tr('Touchez une cotation pour voir le détail avant de valider.')),
          ];
        });
  }
}
