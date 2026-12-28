import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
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
import 'ecran_candidatures_recues.dart' show ouvrirLettre;
import 'ecran_note.dart';
import 'ecran_offres.dart' show ChampFilieres;
import 'organisation.dart';

/// Stagiaires de l'entreprise : étudiants autorisés à accueillir, stages et cotations.
class EcranStagiaires extends ConsumerStatefulWidget {
  const EcranStagiaires({super.key, this.onglet = false});
  final bool onglet;
  @override
  ConsumerState<EcranStagiaires> createState() => _EcranStagiairesState();
}

class _EcranStagiairesState extends ConsumerState<EcranStagiaires> {
  final _q = TextEditingController();
  String _filtre = '';
  bool _tout = false;

  /// Réponse donnée à cette autorisation, ou ce qu'elle est devenue.
  static Etiquette _reponse(CodeStage k) {
    final (t, ton) = switch (k.statut) {
      'revoked' || 'expired' when texte(k.j['my_response']) != 'validee' => k.etat,
      'validated_and_locked' when texte(k.j['my_response']) != 'validee' => nomReponse('cloturee'),
      _ => nomReponse(texte(k.j['my_response'])),
    };
    return Etiquette(t, ton: ton);
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _decliner(CodeStage k) async {
    final m = await demanderMotif(context,
        titre: tr('Décliner ce stage ?'), texte: tr('L’étudiant et son établissement sont prévenus. Son code reste valable auprès de l’autre entreprise.'), oui: tr('Décliner'), modeles: [tr('Toutes nos places de stage sont prises pour cette période.'), tr('Le domaine d’étude ne correspond pas à nos activités.')]);
    if (m != null && mounted) await agirStage(context, ref, 'decliner', {'id': k.id, 'motif': m}, dit: tr('Stage décliné : l’étudiant est prévenu.'));
  }

  Future<void> _envoyer(List<StageSuivi> l) async {
    final ecoles = {for (final s in l) s.etablissement}.join(', ');
    if (!await confirmer(context, titre: tr('Envoyer les cotations ? ({n})', {'n': l.length}), texte: tr('Établissement(s) : {x}. Une cotation envoyée est verrouillée : pour la corriger, il faut demander une rectification.', {'x': ecoles}), oui: tr('Envoyer')) || !mounted) return;
    await agirStage(context, ref, 'lot', {'ids': [for (final s in l) s.id]}, dit: tr('Cotations envoyées à l’établissement.'));
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider);
    if (u == null) return const Scaffold();
    return EcranCharge<EtatStage>(
        etat: ref.watch(stageProvider),
        titre: tr('Stagiaires et cotations'),
        ecart: 12,
        retour: widget.onglet ? null : () => context.canPop() ? context.pop() : context.go(R.pro),
        recharger: () => ref.refresh(stageProvider.future),
        enfants: (e) {
          final c = context.c, attente = [for (final k in e.codes) if (k.actif && texte(k.j['my_response']).isEmpty) k], repondues = [for (final k in e.codes) if (!attente.contains(k)) k], tous = stagesDe(e, 'internships'), mots = normaliser(_q.text).split(' ');
          final prets = [for (final s in tous) if (s.statut == 'brouillon' && s.notee && (texte(objet(s.note['appreciations'])['commentaire']).isNotEmpty || texte(objet(s.note['appreciations'])['points_forts']).isNotEmpty)) s];
          final l = [for (final s in tous) if ((_filtre.isEmpty || (_filtre == 'noter' ? const {'a_faire', 'brouillon', 'unlocked'}.contains(s.statut) : s.statut == 'transmitted_locked')) && mots.every(s.recherche.contains)) s];
          final d = objet(e.j['availability']), ouvert = d['open'] == true;
          return [
            if (peutUne(u, const ['ent.aca.dispo']))
              Rangee(icone: ouvert ? 'check' : 'pause', titre: ouvert ? tr('Ouvert aux stages académiques') : tr('Fermé aux stages académiques'), detail: ouvert ? tr('Les établissements peuvent vous choisir.') : tr('Ouvrez l’accueil pour recevoir des stagiaires.'), action: () => ouvrirPage(context, EcranDisponibilite(d))),
            if (attente.isNotEmpty) TitrePartie(tr('Étudiants à accueillir ({n})', {'n': attente.length})),
            for (final k in attente)
              Bloc(key: ValueKey(k.id), accent: true, enfants: [
                Text(texte(k.etudiant['name']), style: Textes.subtitle.copyWith(color: c.ink)),
                corpsTexte(context, joint([texte(k.etudiant['filiere']), k.etablissement])),
                petitTexte(context, joint([periode(texte(k.lettre['debut']), texte(k.lettre['fin'])), tr('choix n° {n}', {'n': entier(k.j['my_rank']) ?? 1}), sens(k.code)])),
                if (u.peut('ent.aca.decide')) ...[
                  Bouton(tr('Accueillir ce stagiaire'), petit: true, icone: 'check', action: () => ouvrirPage(context, FormulaireAccueil(k))),
                  Wrap(spacing: 16, children: [Lien(tr('Décliner'), action: () => _decliner(k)), Lien(tr('Voir la lettre'), action: () => ouvrirLettre(context, k))]),
                ] else
                  Lien(tr('Voir la lettre'), action: () => ouvrirLettre(context, k)),
              ]),
            if (repondues.isNotEmpty) ...[
              TitrePartie(tr('Autres autorisations reçues ({n})', {'n': repondues.length})),
              for (final k in repondues.take(_tout ? repondues.length : 5))
                Bloc(key: ValueKey(k.id), ecart: 6, enfants: [
                  Align(alignment: AlignmentDirectional.centerStart, child: _reponse(k)),
                  Text(texte(k.etudiant['name']), style: Textes.bodyStrong.copyWith(color: c.ink)),
                  petitTexte(context, joint([texte(k.etudiant['filiere']), k.etablissement, periode(texte(k.lettre['debut']), texte(k.lettre['fin'])), sens(k.code)])),
                  Lien(tr('Voir la lettre'), action: () => ouvrirLettre(context, k)),
                ]),
              if (!_tout && repondues.length > 5) Bouton(tr('Afficher la suite'), petit: true, genre: Genre.secondaire, action: () => setState(() => _tout = true)),
            ],
            if (u.peut('ent.stag.view')) ...[
              TitrePartie(tr('Mes stagiaires')),
              if (prets.isNotEmpty && u.peut('ent.stag.send')) Bouton(tr('Envoyer les cotations prêtes ({n})', {'n': prets.length}), icone: 'send', action: () => _envoyer(prets)),
              if (tous.isNotEmpty) ...[
                Champ(tr('Rechercher un stagiaire'), controle: _q, icone: 'search', action: TextInputAction.search, change: (_) => setState(() {})),
                Filtres(options: {'': tr('Tous'), 'noter': tr('À noter'), 'envoyees': tr('Envoyées')}, valeur: _filtre, change: (v) => setState(() => _filtre = v)),
              ],
              if (l.isEmpty) EtatVide(icone: 'users', titre: tous.isEmpty ? tr('Aucun stagiaire pour l’instant') : tr('Aucun résultat'), texte: tr('Un stagiaire apparaît ici quand vous l’accueillez ou retenez sa candidature à un stage.')),
              for (final s in l) CarteStage(s),
            ],
          ];
        });
  }
}

/// Un stage dans une liste : étudiant, état de la cotation, total.
class CarteStage extends StatelessWidget {
  const CarteStage(this.s, {super.key, this.ecole = false});
  final StageSuivi s;

  /// Vue de l'établissement : le nom de l'entreprise est affiché.
  final bool ecole;
  @override
  Widget build(BuildContext context) {
    final (e, ton) = s.etat;
    return Bloc(key: ValueKey(s.id), ecart: 8, enfants: [
      Wrap(spacing: 8, runSpacing: 4, children: [Etiquette(e, ton: ton), if (s.notee) Etiquette('\u2066${note20(s.note['total'])}/20\u2069', ton: Ton.info), if (s.rectification != null) Etiquette(tr('Rectification demandée'), ton: Ton.attente)]),
      Rangee(icone: 'user', titre: s.nom, detail: joint([s.intitule, ecole ? s.entreprise : s.etablissement, periode(s.debut, s.fin)]), action: () => ouvrirPage(context, EcranStageSuivi(s.id))),
    ]);
  }
}

/// Accueillir un étudiant autorisé : le code se verrouille et le stage est créé.
class FormulaireAccueil extends ConsumerStatefulWidget {
  const FormulaireAccueil(this.k, {super.key});
  final CodeStage k;
  @override
  ConsumerState<FormulaireAccueil> createState() => _FormulaireAccueilState();
}

class _FormulaireAccueilState extends ConsumerState<FormulaireAccueil> {
  late final _moi = ref.read(moiProvider);
  late final _intitule = TextEditingController(text: tr('Stage académique')), _maitre = TextEditingController(text: '${_moi?.prenom ?? ''} ${_moi?.nom ?? ''}'.trim()), _tel = TextEditingController(text: _moi?.telephone);
  late String _debut = texte(widget.k.lettre['debut']), _fin = texte(widget.k.lettre['fin']);
  bool _touche = false, _envoi = false;
  String? _erreur;

  @override
  void dispose() {
    for (final t in [_intitule, _maitre, _tel]) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> _valider() async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _erreur = _maitre.text.trim().isEmpty ? tr('Indiquez le maître de stage.') : _fin.compareTo(_debut) <= 0 ? tr('La fin doit être après le début.') : null);
    if (_erreur != null || !await confirmer(context, titre: tr('Accueillir {x} ?', {'x': isole(texte(widget.k.etudiant['name']))}), texte: tr('Le stage est confirmé et le code se verrouille : l’étudiant ne pourra plus aller ailleurs.'), oui: tr('Accueillir')) || !mounted) return;
    setState(() => _envoi = true);
    final ok = await agirStage(context, ref, 'accueillir', {'id': widget.k.id, 'intitule': _intitule.text.trim().isEmpty ? 'Stage académique' : _intitule.text.trim(), 'debut': _debut, 'fin': _fin, 'maitre': _maitre.text.trim(), 'tel': _tel.text.trim()}, dit: tr('Stage confirmé : l’étudiant et son établissement sont prévenus.'));
    if (!mounted) return;
    setState(() => _envoi = false);
    if (ok) fermer(context);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final n = DateTime.now();
    return EcranFormulaire(titre: tr('Accueillir un stagiaire'), modifie: () => _touche, envoi: _envoi, erreur: _erreur, boutons: [Bouton(tr('Confirmer le stage'), icone: 'check', action: _valider)], enfants: [
      TitreEcran(texte(widget.k.etudiant['name']), texte: joint([texte(widget.k.etudiant['filiere']), widget.k.etablissement])),
      Champ(tr('Intitulé du stage'), controle: _intitule, max: 160, capitales: TextCapitalization.sentences, change: (_) => _touche = true),
      ChampDate(tr('Début'), valeur: _debut, min: DateTime(n.year - 1), max: DateTime(n.year + 3, 12, 31), change: (v) => setState(() {
            _debut = v;
            _touche = true;
          })),
      ChampDate(tr('Fin'), valeur: _fin, min: DateTime(n.year - 1), max: DateTime(n.year + 3, 12, 31), change: (v) => setState(() {
            _fin = v;
            _touche = true;
          })),
      Champ(tr('Maître de stage'), controle: _maitre, max: 160, capitales: TextCapitalization.words, change: (_) => _touche = true),
      Champ(tr('Son téléphone'), controle: _tel, facultatif: true, max: 32, clavier: TextInputType.phone, change: (_) => _touche = true),
    ]);
  }
}

/// Accueil des stages académiques : ouvert ou fermé, places, filières.
class EcranDisponibilite extends ConsumerStatefulWidget {
  const EcranDisponibilite(this.d, {super.key});
  final Json d;
  @override
  ConsumerState<EcranDisponibilite> createState() => _EcranDisponibiliteState();
}

class _EcranDisponibiliteState extends ConsumerState<EcranDisponibilite> {
  late bool _ouvert = widget.d['open'] == true;
  late final _places = TextEditingController(text: widget.d['capacity'] == null ? '' : '${widget.d['capacity']}');
  late final List<String> _filieres = [for (final f in widget.d['fields'] as List? ?? const []) '$f'];
  bool _touche = false, _envoi = false;
  String? _erreur;

  @override
  void dispose() {
    _places.dispose();
    super.dispose();
  }

  Future<void> _enregistrer() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final t = _places.text.trim(), n = int.tryParse(t);
    setState(() => _erreur = t.isEmpty || n != null && n >= 1 && n <= 200 ? null : tr('Nombre de places : entre 1 et 200, ou vide.'));
    if (_erreur != null) return;
    setState(() => _envoi = true);
    final ok = await agirStage(context, ref, 'disponibilite', {'open': _ouvert, 'capacity': n ?? '', 'fields': _filieres}, dit: tr('Disponibilité enregistrée'));
    if (!mounted) return;
    setState(() => _envoi = false);
    if (ok) fermer(context);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    ref.watch(referenceProvider);
    return EcranFormulaire(titre: tr('Accueil des stagiaires'), modifie: () => _touche, envoi: _envoi, erreur: _erreur, boutons: [Bouton(tr('Enregistrer'), icone: 'check', action: _enregistrer)], enfants: [
      Coche(tr('Nous accueillons des stages académiques'), valeur: _ouvert, change: (v) => setState(() {
            _ouvert = v;
            _touche = true;
          })),
      corpsTexte(context, tr('Fermé, aucun étudiant ne peut plus vous choisir. Les stages déjà autorisés continuent.')),
      Champ(tr('Nombre de places'), controle: _places, facultatif: true, clavier: TextInputType.number, change: (_) => _touche = true),
      ChampFilieres(tr('Filières accueillies'), _filieres, () => setState(() => _touche = true), facultatif: true),
    ]);
  }
}
