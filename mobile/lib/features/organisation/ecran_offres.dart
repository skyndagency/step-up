import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/envoi.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/reference.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/formulaire.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../emplois/emplois.dart';
import '../points/gestion/gestion.dart' show ouvrirPage;
import 'ecran_candidatures_recues.dart';
import 'organisation.dart';

/// Offres de l'entreprise : créer, publier, clôturer, dupliquer.
class EcranMesOffres extends ConsumerStatefulWidget {
  const EcranMesOffres({super.key});
  @override
  ConsumerState<EcranMesOffres> createState() => _EcranMesOffresState();
}

class _EcranMesOffresState extends ConsumerState<EcranMesOffres> {
  String _filtre = '';

  Future<void> _statut(Offre o, String statut, String dit) => agirEmploi(context, ref, (api) => api.post('/jobs/offres/${o.j['srv']}/', {'statut': statut}), dit: dit);

  Future<void> _cloturer(Offre o) async {
    if (await confirmer(context, titre: tr('Clôturer cette offre ?'), texte: tr('Les étudiants ne pourront plus postuler. Les candidatures reçues restent à traiter.'), oui: tr('Clôturer')) && mounted) await _statut(o, 'cloturee', tr('Offre clôturée'));
  }

  Future<void> _supprimer(Offre o) async {
    if (await confirmer(context, titre: tr('Supprimer ce brouillon ?'), texte: tr('Cette action est définitive.'), oui: tr('Supprimer'), danger: true) && mounted) await agirEmploi(context, ref, (api) => api.supprimer('/jobs/offres/${o.j['srv']}/'), dit: tr('Brouillon supprimé'));
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider), r = ref.watch(referenceProvider).value;
    if (u == null) return const Scaffold();
    final ecrire = u.peut('ent.offres.edit'), publier = u.peut('ent.offres.publish');
    return EcranCharge<Emplois>(
        etat: ref.watch(emploisProvider),
        titre: tr('Mes offres'),
        ecart: 12,
        retour: () => context.canPop() ? context.pop() : context.go(R.pro),
        recharger: () => ref.refresh(emploisProvider.future),
        pied: (_) => [if (ecrire) Bouton(tr('Nouvelle offre'), icone: 'plus', action: () => ouvrirPage(context, const FormulaireOffre()))],
        enfants: (e) {
          final tous = mesOffres(e, u), l = [for (final o in tous) if (_filtre.isEmpty || o.j['statut'] == _filtre) o];
          return [
            Filtres(options: {'': tr('Toutes'), 'publiee': tr('Publiées'), 'brouillon': tr('Brouillons'), 'cloturee': tr('Clôturées')}, valeur: _filtre, change: (v) => setState(() => _filtre = v)),
            if (l.isEmpty) EtatVide(icone: 'bag', titre: tr('Aucune offre ici'), texte: tr('Créez une offre d’emploi ou de stage : elle est visible par les étudiants dès sa publication.')),
            for (final o in l)
              () {
                final (etat, ton) = etatOffre(o);
                final c = context.c, s = objet(o.j['_stats']), n = entier(s['total']) ?? 0, statut = texte(o.j['statut']);
                return Bloc(key: ValueKey(o.id), enfants: [
                  Wrap(spacing: 8, runSpacing: 4, children: [Etiquette(etat, ton: ton), Etiquette(o.nomContrat)]),
                  Text(o.titre, style: Textes.subtitle.copyWith(color: c.ink)),
                  Text([o.ville, if (o.niveauMin.isNotEmpty) r?.nomNiveau(o.niveauMin) ?? o.niveauMin, if (o.limite.isNotEmpty) tr('jusqu’au {x}', {'x': jour(lireDate(o.limite))})].where((x) => x.isNotEmpty).join(' · '), style: context.corps.copyWith(color: c.ink2)),
                  Text('\u2066${o.reference}\u2069 · ${tr('Candidatures : {n}, transmises : {t}, retenues : {r}', {'n': n, 't': entier(s['transmises']) ?? 0, 'r': entier(s['retenues']) ?? 0})}', style: Textes.caption.copyWith(color: c.ink3)),
                  if (statut == 'brouillon' && publier) Bouton(tr('Publier'), petit: true, icone: 'send', action: () => _statut(o, 'publiee', tr('Offre publiée : elle est visible par les étudiants.'))),
                  if (n > 0 && u.peut('ent.cand.view')) Bouton(tr('Voir les candidatures'), petit: true, genre: Genre.secondaire, icone: 'inbox', action: () => ouvrirPage(context, EcranCandidaturesRecues(offre: o.id))),
                  if (statut != 'cloturee' && ecrire) Bouton(tr('Modifier'), petit: true, genre: Genre.secondaire, icone: 'pen', action: () => ouvrirPage(context, FormulaireOffre(offre: o))),
                  Wrap(spacing: 16, runSpacing: 4, children: [
                    if (ecrire) Lien(tr('Dupliquer'), action: () => ouvrirPage(context, FormulaireOffre(offre: o, copie: true))),
                    if (statut == 'publiee' && publier) Lien(tr('Clôturer'), action: () => _cloturer(o)),
                    if (statut == 'cloturee' && publier) Lien(tr('Rouvrir'), action: () => _statut(o, 'publiee', tr('Offre rouverte'))),
                    if (statut == 'brouillon' && n == 0 && u.peut('ent.offres.delete')) Lien(tr('Supprimer'), action: () => _supprimer(o)),
                  ]),
                ]);
              }(),
          ];
        });
  }
}

/// Créer, modifier ou dupliquer une offre. Un brouillon se garde incomplet ; la publication demande tout.
class FormulaireOffre extends ConsumerStatefulWidget {
  const FormulaireOffre({super.key, this.offre, this.copie = false});
  final Offre? offre;
  final bool copie;
  @override
  ConsumerState<FormulaireOffre> createState() => _FormulaireOffreState();
}

class _FormulaireOffreState extends ConsumerState<FormulaireOffre> {
  late final Offre? _o = widget.offre;
  late final _titre = TextEditingController(text: _o == null ? '' : widget.copie ? '${_o.titre} (copie)' : _o.titre), _desc = TextEditingController(text: _o?.description), _profil = TextEditingController(text: _o?.profil), _salaire = TextEditingController(text: _o?.salaire);
  late String _contrat = _o?.contrat ?? '', _niveau = _o?.niveauMin ?? '', _limite = widget.copie ? '' : _o?.limite ?? '';
  late String _pays = _o == null || _o.pays.isEmpty ? _moi?.pays ?? 'CD' : _o.pays, _ville = _o?.ville ?? _moi?.ville ?? '';
  late final List<String> _filieres = [...?_o?.filieres];
  late final _moi = ref.read(moiProvider);
  late final String _avant = '${_corps()}';
  String? _erreur;
  bool _envoi = false;

  bool get _publiee => !widget.copie && _o?.j['statut'] == 'publiee';

  @override
  void initState() {
    super.initState();
    _avant; // l'état de départ se retient avant toute saisie
  }

  @override
  void dispose() {
    for (final t in [_titre, _desc, _profil, _salaire]) {
      t.dispose();
    }
    super.dispose();
  }

  Json _corps() => {'titre': _titre.text.trim(), 'contrat': _contrat, 'desc': _desc.text.trim(), 'profil': _profil.text.trim(), 'niveau_min': _niveau, 'filieres': [..._filieres], 'pays': _pays, 'ville': _ville, 'limite': _limite, 'salaire': _salaire.text.trim()};

  Future<void> _enregistrer(bool publier) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final manque = [
      if (_titre.text.trim().isEmpty) tr('titre du poste'),
      if (publier || _publiee) ...[
        if (_contrat.isEmpty) tr('type de contrat'),
        if (_desc.text.trim().length < 50) tr('description (50 caractères minimum)'),
        if (_niveau.isEmpty) tr('niveau d’étude minimum'),
        if (_filieres.isEmpty) tr('au moins une filière ciblée'),
        if (_ville.isEmpty) tr('ville'),
        if (_limite.isEmpty || _limite.compareTo(aujourdhui()) < 0) tr('date limite à venir'),
      ],
    ];
    setState(() => _erreur = manque.isEmpty ? null : tr('Complétez : {x}.', {'x': manque.join(', ')}));
    if (manque.isNotEmpty) return;
    if (publier && !await confirmer(context, titre: tr('Publier cette offre ?'), texte: tr('Tous les étudiants sont prévenus et peuvent postuler.'), oui: tr('Publier'))) return;
    if (!mounted) return;
    final k = ProviderScope.containerOf(context, listen: false);
    setState(() => _envoi = true);
    try {
      await ref.read(apiProvider).post('/jobs/offres/', {..._corps(), 'publish': publier, if (_o != null && !widget.copie) 'srv': _o.j['srv']});
    } on ErreurApi catch (e) {
      k.invalidate(emploisProvider);
      if (mounted) {
        setState(() {
          _envoi = false;
          _erreur = messageEnvoi(e);
        });
      }
      return;
    }
    k.invalidate(emploisProvider);
    if (!mounted) return;
    dire(context, publier ? tr('Offre publiée : elle est visible par les étudiants.') : _publiee ? tr('Offre mise à jour') : tr('Brouillon enregistré'));
    fermer(context);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final r = ref.watch(referenceProvider).value, n = _desc.text.trim().length, d = DateTime.now();
    return EcranFormulaire(
        titre: _o == null || widget.copie ? tr('Nouvelle offre') : tr('Modifier l’offre'),
        modifie: () => '${_corps()}' != _avant,
        envoi: _envoi,
        erreur: _erreur,
        boutons: _publiee
            ? [Bouton(tr('Enregistrer les modifications'), icone: 'check', action: () => _enregistrer(false))]
            : [
                if (_moi?.peut('ent.offres.publish') ?? false) Bouton(tr('Publier l’offre'), icone: 'send', action: () => _enregistrer(true)),
                Bouton(tr('Enregistrer le brouillon'), genre: Genre.secondaire, action: () => _enregistrer(false)),
              ],
        enfants: [
          Champ(tr('Titre du poste'), controle: _titre, max: 160, capitales: TextCapitalization.sentences, indice: tr('Ex. : Assistant comptable')),
          ChampListe(tr('Type de contrat'), valeur: contrats()[_contrat] ?? '', choix: [for (final x in contrats().entries) Choix(x.key, x.value)], change: (x) => setState(() => _contrat = x.valeur)),
          Champ(tr('Description détaillée'), controle: _desc, lignes: 6, max: 8000, capitales: TextCapitalization.sentences, action: TextInputAction.newline, indice: tr('Missions, environnement, conditions…'), aide: n < 50 ? tr('{n} caractères sur 50 au minimum', {'n': n}) : null, change: (_) => setState(() {})),
          Champ(tr('Profil recherché'), controle: _profil, facultatif: true, lignes: 3, max: 4000, capitales: TextCapitalization.sentences, action: TextInputAction.newline),
          ChampListe(tr('Niveau d’étude minimum'), valeur: _niveau.isEmpty ? '' : r?.nomNiveau(_niveau) ?? _niveau, choix: r?.niveaux ?? const [], change: (x) => setState(() => _niveau = x.valeur)),
          ChampFilieres(tr('Filières ciblées'), _filieres, () => setState(() {})),
          ChampListe(tr('Pays du poste'), valeur: r?.nomPays(_pays) ?? _pays, choix: r?.pays ?? const [], change: (x) => setState(() {
                if (_pays != x.valeur) _ville = '';
                _pays = x.valeur;
              })),
          ChampListe(tr('Ville'), valeur: _ville, libre: true, choix: [for (final v in r?.villes[_pays] ?? const <String>[]) Choix(v, v)], change: (x) => setState(() => _ville = x.valeur)),
          ChampDate(tr('Date limite de candidature'), valeur: _limite, min: DateTime(d.year, d.month, d.day + 1), max: DateTime(d.year + 2, 12, 31), initiale: DateTime(d.year, d.month, d.day + 30), change: (v) => setState(() => _limite = v)),
          Champ(tr('Rémunération'), controle: _salaire, facultatif: true, max: 120, indice: tr('Ex. : 650 à 800 USD par mois')),
        ]);
  }
}

/// Plusieurs filières : on en ajoute une, on la retire d'un toucher.
class ChampFilieres extends ConsumerWidget {
  const ChampFilieres(this.libelle, this.choisies, this.maj, {super.key, this.facultatif = false});
  final String libelle;
  final List<String> choisies;
  final VoidCallback maj;
  final bool facultatif;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(referenceProvider).value;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 4, children: [
      ChampListe(libelle, facultatif: facultatif, valeur: '', indice: tr('Ajouter une filière'), libre: true, choix: [for (final f in r?.filieres ?? const <Choix>[]) if (!choisies.contains(f.valeur)) f], change: (x) {
        final v = x.valeur.trim();
        if (v.isEmpty || choisies.contains(v)) return;
        choisies.add(v);
        maj();
      }),
      for (final f in choisies)
        Row(children: [
          Expanded(child: Text(f, style: context.corps.copyWith(color: context.c.ink))),
          BoutonIcone('x', libelle: tr('Retirer : {x}', {'x': f}), couleur: context.c.ink3, action: () {
            choisies.remove(f);
            maj();
          }),
        ]),
    ]);
  }
}
