import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reference.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/formulaire.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../coordination/motif.dart';
import '../points/gestion/gestion.dart' show corpsTexte, joint, ouvrirPage, petitTexte;
import '../stage/ecran_stage.dart' show note20, periode;
import '../stage/stage.dart';
import 'organisation.dart';

/// Un stage suivi par l'entreprise ou l'établissement : cotation, rectification, historique et actions du rôle.
class EcranStageSuivi extends ConsumerWidget {
  const EcranStageSuivi(this.id, {super.key});
  final String id;

  Future<void> _valider(BuildContext context, WidgetRef ref, StageSuivi s) async {
    if (!await confirmer(context, titre: tr('Valider cette cotation ?'), texte: tr('{x} reçoit sa note : {n}/20.', {'x': isole(s.nom), 'n': note20(s.note['total'])}), oui: tr('Valider')) || !context.mounted) return;
    await agirStage(context, ref, 'valider', {'ids': [s.id], 'note': ''}, dit: tr('Cotation validée : l’étudiant est prévenu.'));
  }

  Future<void> _envoyer(BuildContext context, WidgetRef ref, StageSuivi s) async {
    if (!await confirmer(context, titre: tr('Envoyer cette cotation ?'), texte: tr('Elle est transmise à {x}, puis verrouillée.', {'x': isole(s.etablissement)}), oui: tr('Envoyer')) || !context.mounted) return;
    await agirStage(context, ref, 'lot', {'ids': [s.id]}, dit: tr('Cotations envoyées à l’établissement.'));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider);
    if (u == null) return const Scaffold();
    final ecole = u.role == 'universite';
    StageSuivi? trouver(EtatStage e) => stagesDe(e, ecole ? 'ongoing' : 'internships').where((s) => s.id == id).firstOrNull;
    return EcranCharge<EtatStage>(
        etat: ref.watch(stageProvider),
        titre: tr('Stage'),
        retour: () => Navigator.pop(context),
        recharger: () => ref.refresh(stageProvider.future),
        pied: (e) {
          final s = trouver(e);
          if (s == null) return const [];
          final apprecie = ['commentaire', 'points_forts'].any((k) => texte(objet(s.note['appreciations'])[k]).isNotEmpty);
          return ecole
              ? [if (s.aValider && u.peut('uni.cot.validate')) Bouton(tr('Valider la cotation'), icone: 'check', action: () => _valider(context, ref, s))]
              : [
                  if (s.statut == 'brouillon' && s.notee && apprecie && u.peut('ent.stag.send')) Bouton(tr('Envoyer à l’établissement'), icone: 'send', action: () => _envoyer(context, ref, s)),
                  if (s.statut != 'transmitted_locked' && u.peut('ent.stag.cotation'))
                    Bouton(s.statut == 'unlocked' ? tr('Corriger la cotation') : s.notee ? tr('Modifier la cotation') : tr('Noter ce stage'), icone: 'pen', genre: s.statut == 'brouillon' && s.notee && apprecie ? Genre.secondaire : Genre.principal, action: () => ouvrirPage(context, FormulaireNote(s))),
                  if (s.rectifiable && u.peut('ent.stag.rectif')) Bouton(tr('Demander une rectification'), genre: Genre.secondaire, icone: 'pen', action: () => ouvrirPage(context, FormulaireNote(s, rectifier: true))),
                ];
        },
        enfants: (e) {
          final s = trouver(e);
          if (s == null) return [EtatVide(icone: 'book', titre: tr('Stage introuvable'), texte: tr('Tirez vers le bas pour actualiser.'))];
          final (etat, ton) = s.etat;
          final c = context.c, n = s.note, avis = objet(n['appreciations']), r = s.rectification, reco = nomRecommandation(texte(n['recommandation'])), fin = lireDate(n['unlock_until']);
          return [
            Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
              Etiquette(etat, ton: ton),
              Semantics(header: true, child: Text(s.nom, style: Textes.titleLg.copyWith(color: c.ink))),
              corpsTexte(context, s.intitule),
            ]),
            if (s.statut == 'unlocked' && fin != null) Alerte(tr('Correction possible jusqu’au {x}.', {'x': '${jour(fin)} \u2066${heure(fin)}\u2069'}), ton: Ton.attente),
            Recu([
              (ecole ? tr('Entreprise') : tr('Établissement'), ecole ? s.entreprise : s.etablissement),
              if (texte(s.etudiant['filiere']).isNotEmpty) (tr('Filière'), texte(s.etudiant['filiere'])),
              (tr('Période'), periode(s.debut, s.fin)),
              if (texte(s.maitre['nom']).isNotEmpty) (tr('Maître de stage'), texte(s.maitre['nom'])),
              (tr('Référence'), sens(s.reference)),
              if (texte(s.lot['ref']).isNotEmpty) (tr('Lot'), sens(texte(s.lot['ref']))),
            ]),
            if (s.notee)
              Bloc(enfants: [
                TitrePartie(tr('Cotation'), petit: true),
                Text('\u2066${note20(n['total'])}/20\u2069', style: Textes.display.copyWith(color: c.ink)),
                Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(tr(texte(n['mention'])), ton: (n['total'] as num) >= 10 ? Ton.ok : Ton.erreur)),
                NotesDetail(objet(n['scores'])),
                if (reco.isNotEmpty) corpsTexte(context, '${tr('Recommandation')} : $reco'),
                for (final (k, nom) in [('points_forts', tr('Points forts')), ('axes', tr('Axes d’amélioration')), ('commentaire', tr('Appréciation'))])
                  if (texte(avis[k]).isNotEmpty) ...[petitTexte(context, nom), corpsTexte(context, texte(avis[k]))],
              ])
            else
              Alerte(ecole ? tr('L’entreprise n’a pas encore noté ce stage.') : tr('Ce stage n’est pas encore noté.'), ton: Ton.attente),
            if (r != null) CarteRectification(r, ouvrir: ecole && u.peut('uni.cot.rectif')),
            for (final x in liste(s.j['rectifications'])) if (x['status'] == 'refusee') Alerte(tr('Rectification refusée : {x}', {'x': texte(x['decision_note'])}), ton: Ton.erreur),
            if (s.journal.isNotEmpty) Historique([for (final x in s.journal) {'at': x['at'], 'actor': x['actor'], 'action': x['action'], 'detail': x['motif']}], auteurs: true),
          ];
        });
  }
}

/// Les trois critères et leur note.
class NotesDetail extends StatelessWidget {
  const NotesDetail(this.notes, {super.key});
  final Json notes;
  @override
  Widget build(BuildContext context) => Column(spacing: 8, children: [
        for (final (k, nom, max) in criteres())
          MergeSemantics(child: Row(children: [Expanded(child: corpsTexte(context, nom)), const SizedBox(width: 12), Text('\u2066${note20(notes[k])}/$max\u2069', style: Textes.bodyStrong.copyWith(color: context.c.ink))])),
      ]);
}

/// Demande de rectification d'une cotation ; [ouvrir] : la personne peut décider.
class CarteRectification extends ConsumerWidget {
  const CarteRectification(this.r, {super.key, this.ouvrir = false, this.nom = ''});
  final Json r;
  final bool ouvrir;
  final String nom;

  Future<void> _refuser(BuildContext context, WidgetRef ref) async {
    final m = await demanderMotif(context, titre: tr('Refuser la rectification ?'), texte: tr('La note transmise reste inchangée. L’entreprise reçoit votre motif.'), oui: tr('Refuser'), modeles: [tr('La justification ne suffit pas à modifier la note.')], libelle: tr('Motif envoyé à l’entreprise'));
    if (m != null && context.mounted) await agirStage(context, ref, 'rectification-decider', {'id': r['id'], 'approve': false, 'note': m}, dit: tr('Rectification refusée : l’entreprise est prévenue.'));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final avant = objet(r['current']), apres = objet(r['proposed']);
    return Bloc(accent: true, enfants: [
      TitrePartie(nom.isEmpty ? tr('Demande de rectification') : nom, petit: true),
      Text('\u2066${note20(avant['total'])}/20 → ${note20(apres['total'])}/20\u2069', style: Textes.title.copyWith(color: context.c.ink)),
      corpsTexte(context, '${motifsRectification()[r['motif']] ?? ''} : ${texte(r['justification'])}'),
      petitTexte(context, joint([texte(r['requested_by']), jour(lireDate(r['at']))])),
      if (ouvrir) ...[
        Bouton(tr('Accepter'), petit: true, icone: 'check', action: () async {
          final h = await Navigator.of(context).push<Choix>(MaterialPageRoute(builder: (_) => EcranListe(titre: tr('Temps laissé pour corriger'), actuel: '', choix: [for (final n in [24, 48, 72]) Choix('$n', tr('{n} heures', {'n': n}))])));
          if (h != null && context.mounted) await agirStage(context, ref, 'rectification-decider', {'id': r['id'], 'approve': true, 'note': '', 'hours': int.parse(h.valeur)}, dit: tr('Rectification acceptée : la cotation est rouverte.'));
        }),
        Bouton(tr('Refuser'), petit: true, genre: Genre.discret, action: () => _refuser(context, ref)),
      ],
    ]);
  }
}

/// Noter un stage, corriger une note rouverte, ou proposer une autre note.
class FormulaireNote extends ConsumerStatefulWidget {
  const FormulaireNote(this.s, {super.key, this.rectifier = false});
  final StageSuivi s;
  final bool rectifier;
  @override
  ConsumerState<FormulaireNote> createState() => _FormulaireNoteState();
}

class _FormulaireNoteState extends ConsumerState<FormulaireNote> {
  /// Note rouverte : on repart de celle que l'établissement a acceptée.
  late final Json _depart = objet(!widget.rectifier && widget.s.statut == 'unlocked' ? objet([...liste(widget.s.j['rectifications']).where((r) => r['status'] == 'approuvee')].lastOrNull?['proposed'])['scores'] ?? widget.s.note['scores'] : widget.s.note['scores']);
  late final _notes = <String, double?>{for (final (k, _, _) in criteres()) k: (_depart[k] as num?)?.toDouble()};
  late final _avant = {..._notes};
  late final Json _avis = objet(widget.s.note['appreciations']);
  late final _forts = TextEditingController(text: texte(_avis['points_forts'])), _axes = TextEditingController(text: texte(_avis['axes'])), _commentaire = TextEditingController(text: texte(_avis['commentaire'])), _raison = TextEditingController();
  late String _reco = texte(widget.s.note['recommandation']);
  String _motif = '';
  bool _touche = false, _envoi = false;
  String? _erreur;

  @override
  void dispose() {
    for (final t in [_forts, _axes, _commentaire, _raison]) {
      t.dispose();
    }
    super.dispose();
  }

  double get _total => _notes.values.fold(0, (a, b) => a + (b ?? 0));

  Future<void> _enregistrer() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final r = widget.rectifier, rouverte = widget.s.statut == 'unlocked', vide = _forts.text.trim().isEmpty && _commentaire.text.trim().isEmpty;
    setState(() => _erreur = _notes.values.contains(null)
        ? tr('Donnez une note à chaque critère.')
        : !r
            ? (rouverte && vide ? tr('Écrivez une appréciation ou des points forts.') : null)
            : _motif.isEmpty
                ? tr('Choisissez un motif.')
                : _raison.text.trim().length < 30
                    ? tr('Expliquez la correction (30 caractères minimum).')
                    : _notes.entries.every((x) => _avant[x.key] == x.value)
                        ? tr('La note proposée est identique à la note transmise.')
                        : null);
    if (_erreur != null) return;
    if (rouverte && !await confirmer(context, titre: tr('Renvoyer la cotation corrigée ?'), texte: tr('Elle repart aussitôt à l’établissement et se verrouille.'), oui: tr('Renvoyer'))) return;
    if (!mounted) return;
    setState(() => _envoi = true);
    final ok = r
        ? await agirStage(context, ref, 'rectification', {'id': widget.s.id, 'motif': _motif, 'justification': _raison.text.trim(), 'proposed': _notes}, dit: tr('Demande envoyée à l’établissement.'))
        : await agirStage(context, ref, 'cotation', {'id': widget.s.id, 'scores': _notes, 'recommandation': _reco, 'appreciations': {'points_forts': _forts.text.trim(), 'axes': _axes.text.trim(), 'commentaire': _commentaire.text.trim()}}, dit: rouverte ? tr('Cotation corrigée et renvoyée.') : tr('Brouillon enregistré'));
    if (!mounted) return;
    setState(() => _envoi = false);
    if (ok) fermer(context);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final r = widget.rectifier, complet = !_notes.values.contains(null), motifs = motifsRectification();
    void champ(VoidCallback f) => setState(() {
          f();
          _touche = true;
          _erreur = null;
        });
    return EcranFormulaire(
        titre: r ? tr('Demander une rectification') : tr('Cotation de fin de stage'),
        modifie: () => _touche,
        envoi: _envoi,
        erreur: _erreur,
        boutons: [Bouton(r ? tr('Envoyer la demande') : widget.s.statut == 'unlocked' ? tr('Renvoyer la cotation corrigée') : tr('Enregistrer'), icone: r ? 'send' : 'check', action: _enregistrer)],
        enfants: [
          TitreEcran(widget.s.nom, texte: joint([widget.s.intitule, widget.s.etablissement])),
          for (final (k, nom, max) in criteres())
            ChampListe('$nom (\u2066/$max\u2069)', valeur: _notes[k] == null ? '' : '\u2066${note20(_notes[k])}/$max\u2069', choix: [for (var i = max * 2; i >= 0; i--) Choix('${i / 2}', '\u2066${note20(i / 2)}/$max\u2069')], change: (x) => champ(() => _notes[k] = double.parse(x.valeur))),
          Bloc(enfants: [
            petitTexte(context, r ? tr('Note proposée') : tr('Total')),
            Text(complet ? '\u2066${note20(_total)}/20\u2069' : '—', style: Textes.display.copyWith(color: context.c.ink)),
            if (complet) Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(tr(mentionDe(_total)), ton: _total >= 10 ? Ton.ok : Ton.erreur)),
          ]),
          if (r) ...[
            ChampListe(tr('Motif'), valeur: motifs[_motif] ?? '', choix: [for (final m in motifs.entries) Choix(m.key, m.value)], change: (x) => champ(() => _motif = x.valeur)),
            Champ(tr('Pourquoi corriger ?'), controle: _raison, lignes: 4, max: 2000, capitales: TextCapitalization.sentences, action: TextInputAction.newline, change: (_) => _touche = true),
          ] else ...[
            ChampListe(tr('Recommandation'), facultatif: true, valeur: nomRecommandation(_reco), choix: [for (final k in const ['embauche', 'prolongation', 'recommande', 'reserve', 'non']) Choix(k, nomRecommandation(k))], change: (x) => champ(() => _reco = x.valeur)),
            Champ(tr('Points forts'), controle: _forts, facultatif: true, lignes: 3, max: 3000, capitales: TextCapitalization.sentences, action: TextInputAction.newline, change: (_) => _touche = true),
            Champ(tr('Axes d’amélioration'), controle: _axes, facultatif: true, lignes: 3, max: 3000, capitales: TextCapitalization.sentences, action: TextInputAction.newline, change: (_) => _touche = true),
            Champ(tr('Appréciation'), controle: _commentaire, lignes: 4, max: 3000, capitales: TextCapitalization.sentences, action: TextInputAction.newline, aide: tr('Nécessaire pour envoyer la cotation à l’établissement.'), change: (_) => _touche = true),
          ],
        ]);
  }
}
