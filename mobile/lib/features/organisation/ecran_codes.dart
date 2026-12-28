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
import '../stage/ecran_stage.dart' show periode;
import '../stage/stage.dart';
import 'ecran_candidatures_recues.dart' show ouvrirLettre;
import 'organisation.dart';

/// Autorisations de stage de l'établissement : demandes des étudiants, étudiants et leurs codes.
class EcranCodes extends ConsumerStatefulWidget {
  const EcranCodes({super.key, this.onglet = false});
  final bool onglet;
  @override
  ConsumerState<EcranCodes> createState() => _EcranCodesState();
}

class _EcranCodesState extends ConsumerState<EcranCodes> {
  static const _pas = 25;
  final _q = TextEditingController();
  String? _vue;
  int _montres = _pas;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _refuser(DemandeStage d) async {
    final m = await demanderMotif(context, titre: tr('Refuser cette demande ?'), texte: tr('L’étudiant est prévenu et peut déposer une nouvelle demande.'), oui: tr('Refuser'), modeles: [tr('La période demandée ne correspond pas au calendrier de l’établissement.'), tr('Choisissez une entreprise en rapport avec votre filière.')]);
    if (m != null && mounted) await agirStage(context, ref, 'demande-refuser', {'id': d.id, 'reason': m}, dit: tr('Demande refusée : l’étudiant est prévenu.'));
  }

  Future<void> _revoquer(CodeStage k) async {
    final m = await demanderMotif(context, titre: tr('Révoquer ce code ?'), texte: tr('Il ne pourra plus servir à postuler. Les candidatures déjà envoyées continuent. L’étudiant est prévenu.'), oui: tr('Révoquer'), modeles: const [], max: 300);
    if (m != null && mounted) await agirStage(context, ref, 'revoquer', {'id': k.id, 'motif': m}, dit: tr('Code révoqué : l’étudiant est prévenu.'));
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider), r = ref.watch(referenceProvider).value;
    if (u == null) return const Scaffold();
    final demandes = u.peut('uni.dem.view'), etudiants = peutUne(u, const ['uni.codes.generate', 'uni.codes.revoke', 'uni.codes.letters', 'uni.etu.view']);
    final vue = _vue ?? (demandes ? 'd' : 'e'), n = entier(ref.watch(stageProvider).value?.j['pending_requests']) ?? 0;
    return EcranCharge<EtatStage>(
        etat: ref.watch(stageProvider),
        titre: tr('Codes de stage'),
        ecart: 12,
        onglets: demandes && etudiants ? BandeOnglets(options: {'d': n == 0 ? tr('Demandes') : '${tr('Demandes')} ($n)', 'e': tr('Étudiants')}, valeur: vue, change: (v) => setState(() => _vue = v)) : null,
        retour: widget.onglet ? null : () => context.canPop() ? context.pop() : context.go(R.pro),
        recharger: () => ref.refresh(stageProvider.future),
        enfants: (e) {
          final c = context.c;
          if (vue == 'd') {
            return [
              if (e.demandes.isEmpty) EtatVide(icone: 'key', titre: tr('Aucune demande'), texte: tr('Les demandes d’autorisation de stage de vos étudiants arrivent ici.')),
              for (final d in [...e.demandes.where((d) => d.statut == 'pending_department'), ...e.demandes.where((d) => d.statut != 'pending_department').take(_montres)])
                () {
                  final (etat, ton) = d.etat;
                  final s = objet(d.j['student']), ferme = [for (final k in ['company_1', 'company_2']) if (objet(d.j[k])['available'] == false) texte(objet(d.j[k])['name'])];
                  return Bloc(key: ValueKey(d.id), enfants: [
                    Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(etat, ton: ton)),
                    Text(texte(s['name']), style: Textes.subtitle.copyWith(color: c.ink)),
                    corpsTexte(context, joint([texte(s['filiere']), r?.nomNiveau(texte(s['niveau'])) ?? texte(s['niveau'])])),
                    corpsTexte(context, d.entreprises.map((x) => joint([x.nom, x.ville])).join('\n')),
                    petitTexte(context, joint([periode(d.debut, d.fin), tr('demandé le {x}', {'x': jour(lireDate(d.creeLe))})])),
                    if (texte(d.j['motivation']).isNotEmpty) corpsTexte(context, '« ${texte(d.j['motivation'])} »'),
                    if (d.motif.isNotEmpty) petitTexte(context, tr('Motif : {x}', {'x': d.motif})),
                    if (d.statut == 'pending_department') ...[
                      if (ferme.isNotEmpty) Alerte(tr('Plus disponible pour un stage académique : {x}.', {'x': ferme.join(', ')}), ton: Ton.attente),
                      if (u.peut('uni.dem.approve') && u.peut('uni.codes.generate') && ferme.isEmpty) Bouton(tr('Valider et créer le code'), petit: true, icone: 'check', action: () => ouvrirPage(context, FormulaireCode(s, demande: d))),
                      if (u.peut('uni.dem.reject')) Bouton(tr('Refuser'), petit: true, genre: Genre.discret, action: () => _refuser(d)),
                    ] else if (d.j['code'] is Map && u.peut('uni.codes.letters'))
                      Lien(tr('Voir la lettre'), action: () => ouvrirLettre(context, CodeStage(objet(d.j['code'])))),
                  ]);
                }(),
            ];
          }
          final mots = normaliser(_q.text).split(' ');
          final l = [for (final s in liste(e.j['students'])) if (mots.every(normaliser([texte(s['name']), texte(s['filiere']), texte(s['suId']), for (final k in liste(s['codes'])) texte(k['code'])].join(' ')).contains)) s];
          return [
            Champ(tr('Rechercher un étudiant'), controle: _q, icone: 'search', indice: tr('Nom, filière ou code'), action: TextInputAction.search, change: (_) => setState(() => _montres = _pas)),
            petitTexte(context, tr('Étudiants : {n}', {'n': l.length})),
            if (l.isEmpty) EtatVide(icone: 'users', titre: tr('Aucun étudiant'), texte: tr('Les étudiants inscrits sur STEP-Up avec votre établissement s’affichent ici.')),
            for (final s in l.take(_montres))
              () {
                final codes = [for (final k in liste(s['codes'])) CodeStage(k)], k = codes.where((k) => k.actif).firstOrNull ?? codes.firstOrNull;
                return Bloc(key: ValueKey(s['id']), ecart: 8, enfants: [
                  Text(texte(s['name']), style: Textes.subtitle.copyWith(color: c.ink)),
                  corpsTexte(context, joint([texte(s['filiere']), r?.nomNiveau(texte(s['niveau'])) ?? texte(s['niveau'])])),
                  if (k == null)
                    petitTexte(context, tr('Aucun code de stage'))
                  else ...[
                    Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [Text('\u2066${k.code}\u2069', style: Textes.bodyStrong.copyWith(color: c.ink)), Etiquette(k.etat.$1, ton: k.etat.$2)]),
                    petitTexte(context, joint([periode(texte(k.lettre['debut']), texte(k.lettre['fin'])), for (final x in k.entreprises) '${x.nom} (${nomReponse(x.reponse).$1})'])),
                  ],
                  if ((k == null || !k.actif) && u.peut('uni.codes.generate')) Bouton(k == null ? tr('Créer un code') : tr('Nouveau code'), petit: true, icone: 'key', genre: Genre.secondaire, action: () => ouvrirPage(context, FormulaireCode(s))),
                  if (k != null)
                    Wrap(spacing: 16, children: [
                      if (u.peut('uni.codes.letters')) Lien(tr('Voir la lettre'), action: () => ouvrirLettre(context, k)),
                      if (k.actif && u.peut('uni.codes.revoke')) Lien(tr('Révoquer'), action: () => _revoquer(k)),
                    ]),
                ]);
              }(),
            if (l.length > _montres) Bouton(tr('Afficher la suite'), genre: Genre.secondaire, action: () => setState(() => _montres += _pas)),
          ];
        });
  }
}

/// Code et lettre de stage : à partir d'une demande, ou directement pour un étudiant.
class FormulaireCode extends ConsumerStatefulWidget {
  const FormulaireCode(this.s, {super.key, this.demande});
  final Json s;
  final DemandeStage? demande;
  @override
  ConsumerState<FormulaireCode> createState() => _FormulaireCodeState();
}

class _FormulaireCodeState extends ConsumerState<FormulaireCode> {
  static String _dans(int j) {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day + j).toIso8601String().substring(0, 10);
  }

  // Ces textes vont dans la lettre officielle : ils restent en français.
  late String _debut = widget.demande?.debut ?? _dans(14), _fin = widget.demande?.fin ?? _dans(75);
  late final _duree = TextEditingController(text: '${_mois()} mois'), _promotion = TextEditingController(text: _niveau()), _faculte = TextEditingController(text: texte(widget.s['filiere']).isEmpty ? '' : 'Filière ${texte(widget.s['filiere'])}');
  final _encadreur = TextEditingController(), _objet = TextEditingController();
  Choix? _un, _deux;
  bool _touche = false, _envoi = false;
  String? _erreur;

  int _mois() {
    final a = DateTime.tryParse(_debut), b = DateTime.tryParse(_fin);
    return a == null || b == null ? 1 : (b.difference(a).inDays / 30.4).round().clamp(1, 24);
  }

  String _niveau() {
    final n = texte(widget.s['niveau']);
    return n.isEmpty ? '' : ref.read(referenceProvider).value?.nomNiveau(n) ?? n;
  }

  @override
  void dispose() {
    for (final t in [_duree, _promotion, _faculte, _encadreur, _objet]) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> _creer() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final d = widget.demande;
    setState(() => _erreur = _fin.compareTo(_debut) <= 0
        ? tr('La fin doit être après le début.')
        : _encadreur.text.trim().isEmpty
            ? tr('Indiquez l’encadreur académique.')
            : d == null && (_un == null || _deux == null)
                ? tr('Choisissez les 2 entreprises autorisées.')
                : null);
    if (_erreur != null) return;
    final lettre = {'debut': _debut, 'fin': _fin, 'duree': _duree.text.trim(), 'promotion': _promotion.text.trim(), 'faculte': _faculte.text.trim(), 'encadreur': _encadreur.text.trim(), 'objet': _objet.text.trim()};
    if (!await confirmer(context, titre: tr('Créer le code de stage ?'), texte: tr('La lettre officielle part à {x}, et les 2 entreprises sont informées.', {'x': isole(texte(widget.s['name']))}), oui: tr('Créer et envoyer')) || !mounted) return;
    setState(() => _envoi = true);
    final ok = d == null
        ? await agirStage(context, ref, 'generer', {...lettre, 'student': widget.s['id'], 'companies': [_un!.valeur, _deux!.valeur]}, dit: tr('Code créé et envoyé à l’étudiant.'))
        : await agirStage(context, ref, 'demande-valider', {'id': d.id, 'letter': lettre}, dit: tr('Code créé et envoyé à l’étudiant.'));
    if (!mounted) return;
    setState(() => _envoi = false);
    if (ok) fermer(context);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final d = widget.demande, n = DateTime.now(), ouvertes = ref.watch(stageProvider).value?.entreprises ?? const <Json>[];
    List<Choix> choix(Choix? autre) => [for (final e in ouvertes) if (texte(e['id']) != autre?.valeur) Choix(texte(e['id']), texte(e['name']), detail: joint([texte(e['ville']), for (final f in (e['fields'] as List? ?? const []).take(3)) '$f']))];
    void champ(VoidCallback f) => setState(() {
          f();
          _touche = true;
          _erreur = null;
        });
    return EcranFormulaire(titre: tr('Code de stage'), modifie: () => _touche, envoi: _envoi, erreur: _erreur, boutons: [Bouton(tr('Créer le code'), icone: 'key', action: _creer)], enfants: [
      TitreEcran(texte(widget.s['name']), texte: d == null ? texte(widget.s['filiere']) : tr('Valable seulement chez {a} et {b}.', {'a': d.entreprises.first.nom, 'b': d.entreprises.last.nom})),
      if (d == null) ...[
        if (ouvertes.length < 2) Alerte(tr('Il faut au moins 2 entreprises ouvertes aux stages académiques. Réessayez plus tard.'), ton: Ton.attente),
        ChampListe(tr('Entreprise n° 1'), valeur: _un?.nom ?? '', choix: choix(_deux), recherche: tr('Rechercher une entreprise'), change: (x) => champ(() => _un = x)),
        ChampListe(tr('Entreprise n° 2'), valeur: _deux?.nom ?? '', choix: choix(_un), recherche: tr('Rechercher une entreprise'), change: (x) => champ(() => _deux = x)),
      ],
      ChampDate(tr('Début du stage'), valeur: _debut, min: DateTime(n.year - 1), max: DateTime(n.year + 3, 12, 31), change: (v) => champ(() {
            _debut = v;
            _duree.text = '${_mois()} mois';
          })),
      ChampDate(tr('Fin du stage'), valeur: _fin, min: DateTime(n.year - 1), max: DateTime(n.year + 3, 12, 31), change: (v) => champ(() {
            _fin = v;
            _duree.text = '${_mois()} mois';
          })),
      Champ(tr('Encadreur académique'), controle: _encadreur, max: 160, capitales: TextCapitalization.words, indice: tr('Ex. : Prof. Kabasele'), change: (_) => _touche = true),
      Champ(tr('Durée écrite dans la lettre'), controle: _duree, facultatif: true, max: 60, change: (_) => _touche = true),
      Champ(tr('Promotion'), controle: _promotion, facultatif: true, max: 60, change: (_) => _touche = true),
      Champ(tr('Faculté ou département'), controle: _faculte, facultatif: true, max: 160, change: (_) => _touche = true),
      Champ(tr('Objet du stage'), controle: _objet, facultatif: true, lignes: 2, max: 500, capitales: TextCapitalization.sentences, change: (_) => _touche = true),
    ]);
  }
}
