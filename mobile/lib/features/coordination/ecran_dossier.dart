import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/modeles.dart';
import '../../core/reference.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/fichier_serveur.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../cohorte/resume.dart';
import '../cv/ecran_apercu.dart';
import '../messages/ecran_ecrire.dart';
import 'jury.dart';
import 'motif.dart';

/// Un dossier de la Cohorte : évaluation, formulaire, pièces, historique ; puis la décision de l'étape.
class EcranDossier extends ConsumerStatefulWidget {
  const EcranDossier(this.numero, this.id, {super.key});

  /// Cohorte choisie dans la liste (clé de [juryProvider]).
  final int? numero;
  final int id;
  @override
  ConsumerState<EcranDossier> createState() => _EcranDossierState();
}

class _EcranDossierState extends ConsumerState<EcranDossier> {
  final _commentaire = TextEditingController();
  String _onglet = 'eval';
  Notes _notes = {};
  bool _lu = false, _modifie = false, _envoi = false;

  /// Copie chiffrée de ma grille tant qu'elle n'est pas enregistrée : une coupure ou un appel ne fait pas perdre les notes.
  late final _coffre = ref.read(apiProvider).coffre;
  late final String _cle = 'grille-${ref.read(moiProvider)?.id}-${widget.id}';
  Json? _secours;
  String _base0 = '';
  Timer? _garde;

  @override
  void initState() {
    super.initState();
    _coffre.lireSecours(_cle).then((t) {
      if (t == null || !mounted || _modifie) return;
      setState(() {
        _secours = objet(jsonDecode(t));
        _lu = false;
      });
    }).ignore();
  }

  void _garder() {
    _garde?.cancel();
    _garde = Timer(const Duration(milliseconds: 800), _ecrire);
  }

  void _ecrire() {
    _garde?.cancel();
    if (_modifie) _coffre.ecrireSecours(_cle, jsonEncode({'base': _base0, 'notes': _notes, 'texte': _commentaire.text})).ignore();
  }

  void _oublier() {
    _garde?.cancel();
    _coffre.ecrireSecours(_cle, null).ignore();
  }
  String? _erreur;

  /// Cases en cours d'envoi, montrées tout de suite.
  final _coches = <(String, String), bool>{};
  int _enFile = 0;
  Future<void> _suite = Future.value();

  /// Dernier motif saisi par décision : repris si l'envoi échoue.
  final _motifs = <String, String>{};

  @override
  void dispose() {
    _garde?.cancel();
    _commentaire.dispose();
    super.dispose();
  }

  /// Reprend ma grille du serveur, sauf si je suis en train de la modifier.
  void _reprendre(DossierJury d, int moi, {required bool ouverte}) {
    if (_lu && _modifie) return;
    _lu = true;
    _notes = {...d.notesDe(moi)};
    final t = d.commentaireDe(moi);
    if (_commentaire.text.trim() != t) _commentaire.text = t;
    _base0 = jsonEncode([_notes, t]);
    final s = _secours;
    if (s == null) return;
    _secours = null;
    // Grille enregistrée depuis un autre appareil, ou dossier clos : la copie du téléphone est dépassée.
    if (!ouverte || s['base'] != _base0) return _oublier();
    _notes = {for (final x in objet(s['notes']).entries) x.key: (x.value as num).toDouble()};
    _commentaire.text = texte(s['texte']);
    _modifie = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) dire(context, tr('Votre dernière saisie non envoyée a été retrouvée.'));
    });
  }

  void _noter(String c, double? v) => setState(() {
        _modifie = true;
        v == null ? _notes.remove(c) : _notes[c] = v;
        _garder();
      });

  /// Envoi commun : bloque l'écran, puis relit le dossier, même en cas d'erreur (un autre juré a pu passer avant).
  Future<bool> _envoyer(Future<void> Function(Api) f) async {
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider);
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      await f(api);
      k.invalidate(juryProvider);
      return true;
    } on ErreurApi catch (e) {
      k.invalidate(juryProvider);
      if (mounted) {
        setState(() => _erreur = messageErreur(e));
        dire(context, messageErreur(e));
      }
      return false;
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Future<void> _enregistrer(DossierJury d, int moi) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final t = _commentaire.text.trim(), n = {..._notes};
    final fait = await _envoyer((api) async {
      await enregistrerGrille(api, d, moi, n, t);
      // La grille enregistrée remplace la précédente, même si la relecture qui suit échoue.
      d.j['evals'] = {...objet(d.j['evals']), 'srv-u$moi': {'scores': n, 'comment': t}};
      _modifie = false;
      _oublier();
    });
    if (!fait || !mounted) return;
    dire(context, tr('Votre grille est enregistrée.'));
  }

  /// Les cases partent l'une après l'autre : le serveur relit puis réécrit toute la liste à chaque envoi.
  void _cocher(DossierJury d, String genre, String cle, bool v) {
    setState(() => _coches[(genre, cle)] = v);
    final api = ref.read(apiProvider), k = ProviderScope.containerOf(context, listen: false);
    _enFile++;
    _suite = _suite.then((_) async {
      try {
        await controler(api, d, genre, cle, v);
        d.j[genre] = {...objet(d.j[genre]), cle: v};
      } on ErreurApi catch (e) {
        if (mounted) dire(context, messageErreur(e));
      }
      if (--_enFile > 0) return;
      // Dernier envoi : on relit le serveur, puis les cases montrent ce qu'il a gardé.
      k.invalidate(juryProvider);
      try {
        if (mounted) await ref.read(juryProvider(widget.numero).future);
      } catch (_) {
        // Relecture manquée : les cases envoyées restent dans le dossier affiché.
      }
      if (mounted && _enFile == 0) setState(_coches.clear);
    });
  }

  Future<void> _avancer(DossierJury d, String vers) async {
    final cohorte = d.nomCohorte;
    var motif = '';
    switch (vers) {
      case 'elimine':
        motif = await demanderMotif(context, initial: _motifs[vers] ?? '', titre: tr('Éliminer ce dossier ?'), texte: tr('{x} ne remplit pas les critères de base. Cette décision est définitive.', {'x': isole(d.nom)}), oui: tr('Éliminer et prévenir'), modeles: [tr('Statut académique non vérifiable.'), tr('Incohérences ou pièces non authentiques dans le dossier.'), tr('Disponibilité insuffisante pour le programme.')]) ?? '';
        if (motif.isEmpty) return;
      case 'non_retenu':
        motif = await demanderMotif(context, initial: _motifs[vers] ?? '', titre: tr('Ne pas retenir ce candidat ?'), texte: tr('{x} pourra repostuler à la prochaine cohorte. Cette décision est définitive.', {'x': isole(d.nom)}), oui: tr('Confirmer et prévenir'), modeles: [tr('Score inférieur au seuil d’admission.'), tr('Quotas atteints pour le volet choisi.')]) ?? '';
        if (motif.isEmpty) return;
      case 'admis':
        if (!await confirmer(context, titre: tr('Admettre {x} ?', {'x': isole(d.nom)}), texte: tr('Score moyen {n}/100. Le candidat est prévenu de son admission en {c}. Cette décision est définitive.', {'n': points(d.score), 'c': cohorte}), oui: tr('Admettre'))) return;
      case 'attente':
        if (!await confirmer(context, titre: tr('Placer en liste d’attente ?'), texte: tr('Le candidat est prévenu : seuil atteint, sous réserve des places. Cette décision est définitive.'), oui: tr('Placer en liste d’attente'))) return;
      case 'entretien':
        if (!await confirmer(context, titre: tr('Valider la présélection ?'), texte: tr('Le candidat est prévenu qu’il sera convoqué à un entretien et à un test pratique.'), oui: tr('Valider et prévenir'))) return;
    }
    if (!mounted) return;
    if (motif.isNotEmpty) _motifs[vers] = motif;
    await _suite; // les cases cochées arrivent avant la décision
    if (!mounted || !await _envoyer((api) => avancer(api, d, vers, motif: motif)) || !mounted) return;
    dire(context, switch (vers) {
      'preselection' => tr('Présélection documentaire ouverte.'),
      'deliberation' => tr('Dossier en délibération.'),
      'admis' => tr('Admis. Le candidat est prévenu.'),
      _ => tr('Étape enregistrée. Le candidat est prévenu.'),
    });
  }

  Future<void> _quitter() async {
    if (_modifie && !await confirmer(context, titre: tr('Quitter sans enregistrer ?'), texte: tr('Vos notes et votre commentaire ne sont pas encore enregistrés.'), oui: tr('Quitter'), danger: true)) return;
    _modifie = false;
    _oublier();
    if (mounted) fermer(context);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider);
    if (u == null) return const Scaffold();
    return PopScope(
        canPop: !_envoi && !_modifie,
        onPopInvokedWithResult: (sorti, _) {
          if (!sorti && !_envoi) _quitter();
        },
        child: AbsorbPointer(
            absorbing: _envoi,
            child: EcranCharge<Jury>(
                etat: ref.watch(juryProvider(widget.numero)),
                titre: tr('Dossier de la Cohorte'),
                retour: () => Navigator.maybePop(context),
                recharger: () => ref.refresh(juryProvider(widget.numero).future),
                pied: (jury) {
                  final d = jury.dossier(widget.id);
                  return d == null ? const [] : _pied(d, u);
                },
                enfants: (jury) {
                  final d = jury.dossier(widget.id);
                  if (d == null) return [EtatVide(icone: 'inbox', titre: tr('Dossier introuvable'), texte: tr('Tirez vers le bas pour actualiser.'))];
                  _reprendre(d, u.id, ouverte: u.peut('coord.coh.eval') && !d.final_);
                  final (etape, ton) = etapeJury(d.statut);
                  final c = context.c;
                  return [
                    Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
                      Etiquette(etape, ton: ton),
                      Semantics(header: true, child: Text(d.nom, style: Textes.titleLg.copyWith(color: c.ink))),
                      Text([if (d.universite.isNotEmpty) isole(d.universite), if (texte(objet(d.formulaire['B'])['filiere']).isNotEmpty) isole(texte(objet(d.formulaire['B'])['filiere']))].join(' · '), style: context.corps.copyWith(color: c.ink2)),
                      Text(tr('{r} · déposé le {d}', {'r': '\u2066${d.reference}\u2069', 'd': jour(d.deposeLe)}), style: Textes.caption.copyWith(color: c.ink3)),
                      if (d.email.isNotEmpty) Lien(tr('Écrire au candidat'), action: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranEcrire(a: {d.email: d.nom}, sujet: tr('Votre dossier {c} · {r}', {'c': d.nomCohorte, 'r': d.reference}))))),
                    ]),
                    if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
                    if (d.final_) _Decision(d),
                    Filtres(options: {'eval': tr('Évaluation'), 'form': tr('Formulaire'), 'pieces': tr('Pièces et CV'), 'histo': tr('Historique')}, valeur: _onglet, change: (v) => setState(() => _onglet = v)),
                    ...switch (_onglet) {
                      'form' => [ref.watch(referenceProvider).value == null ? const Squelette(hauteur: 280) : ResumeFormulaire(d.formulaire, ref.watch(referenceProvider).value!, universite: d.universite)],
                      'pieces' => _pieces(d),
                      'histo' => [Historique(d.historique, auteurs: true)],
                      _ => _evaluation(d, u),
                    },
                  ];
                })));
  }

  List<Widget> _pied(DossierJury d, Utilisateur u) {
    if (d.final_) return const [];
    if (_modifie) return [Bouton(tr('Enregistrer ma grille'), icone: 'check', action: () => _enregistrer(d, u.id))];
    if (MediaQuery.viewInsetsOf(context).bottom > 0) return const []; // clavier ouvert : place au texte
    final avance = u.peut('coord.coh.advance'), decide = u.peut('coord.coh.decide');
    return switch (d.statut) {
      'deposee' => [if (avance) Bouton(tr('Ouvrir la présélection documentaire'), action: () => _avancer(d, 'preselection'))],
      'preselection' => [
          if (avance) Bouton(tr('Valider et convoquer à l’entretien'), icone: 'check', action: _base(d) ? () => _avancer(d, 'entretien') : null),
          if (decide) Bouton(tr('Éliminer (critères de base)'), genre: Genre.discret, action: () => _avancer(d, 'elimine')),
        ],
      'entretien' => [if (avance) Bouton(tr('Passer en délibération'), action: d.grillesCompletes > 0 ? () => _avancer(d, 'deliberation') : null)],
      'deliberation' => [
          if (decide) ...[
            Text(d.score >= d.seuil ? tr('Score moyen : {n}/100 · seuil {s} atteint', {'n': points(d.score), 's': d.seuil}) : tr('Score moyen : {n}/100 · sous le seuil de {s}, admission impossible', {'n': points(d.score), 's': d.seuil}), textAlign: TextAlign.center, style: Textes.label.copyWith(color: d.score >= d.seuil ? context.c.ok : context.c.err)),
            if (d.score >= d.seuil) ...[
              Bouton(tr('Admettre en {x}', {'x': d.nomCohorte}), icone: 'check', action: () => _avancer(d, 'admis')),
              Bouton(tr('Placer en liste d’attente'), genre: Genre.secondaire, action: () => _avancer(d, 'attente')),
            ],
            Bouton(tr('Ne pas retenir'), genre: Genre.discret, action: () => _avancer(d, 'non_retenu')),
          ],
        ],
      _ => const [],
    };
  }

  bool _cochee(DossierJury d, String genre, String cle) => _coches[(genre, cle)] ?? d.coche(genre, cle);
  bool _base(DossierJury d) => eliminatoires().keys.every((k) => _cochee(d, 'elim', k));

  List<Widget> _evaluation(DossierJury d, Utilisateur u) {
    final c = context.c, note = u.peut('coord.coh.eval') && !d.final_, autres = d.autres(u.id), t = total(_notes);
    Widget cases(String genre, Map<String, String> l, bool ouvert) => Column(spacing: 4, children: [
          for (final e in l.entries)
            ouvert
                ? Coche(e.value, valeur: _cochee(d, genre, e.key), change: (v) => _cocher(d, genre, e.key, v))
                : MergeSemantics(
                    child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
                          Semantics(label: _cochee(d, genre, e.key) ? tr('Validé') : tr('Non validé'), child: Icone(_cochee(d, genre, e.key) ? 'check' : 'x', taille: 20, couleur: _cochee(d, genre, e.key) ? c.ok : c.ink3)),
                          Expanded(child: Text(e.value, style: context.corps.copyWith(color: c.ink))),
                        ]))),
        ]);
    return [
      if (d.statut == 'preselection' && !_base(d) && !_modifie) Alerte(tr('Cochez les trois critères de base pour convoquer le candidat à l’entretien.'), ton: Ton.attente),
      if (d.statut == 'entretien' && d.grillesCompletes == 0 && !_modifie) Alerte(tr('Une grille complète (5 critères) est nécessaire avant la délibération.'), ton: Ton.attente),
      Bloc(enfants: [TitrePartie(tr('1. Critères de base'), petit: true), cases('elim', eliminatoires(), note && d.aTraiter)]),
      Bloc(enfants: [
        TitrePartie(tr('2. Résultat du jury'), petit: true),
        Jauge(libelle: tr('Moyenne du jury'), valeur: d.jures == 0 ? '–/100' : '${points(d.score)}/100', part: d.score / 100, forte: d.grillesCompletes > 0 && d.score >= d.seuil),
        Text(tr('Grilles complètes : {n} sur {j} · seuil {s}/100', {'n': d.grillesCompletes, 'j': d.jures, 's': d.seuil}), style: Textes.caption.copyWith(color: c.ink3)),
        for (final (nom, points_, entiere, com) in autres)
          MergeSemantics(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${isole(nom)} · ${points(points_)}/100${entiere ? '' : ' (${tr('grille incomplète')})'}', style: Textes.bodyStrong.copyWith(color: c.ink)),
            if (com.isNotEmpty) Text(tr('« {x} »', {'x': isole(com)}), style: context.corps.copyWith(color: c.ink2)),
          ])),
      ]),
      if (note) ...[
        TitrePartie(tr('3. Ma grille sur 100')),
        for (final x in criteres()) _Note(x, _notes[x.id], (v) => _noter(x.id, v)),
        Champ(tr('Mon commentaire'), controle: _commentaire, facultatif: true, lignes: 3, max: 2000, capitales: TextCapitalization.sentences, change: (_) => setState(() {
              _modifie = true;
              _garder();
            })),
        Bloc(accent: true, enfants: [Jauge(libelle: complete(_notes) ? tr('Mon total') : tr('Mon total (critères notés : {n} sur 5)', {'n': _notes.length}), valeur: '${points(t)}/100', part: t / 100, forte: complete(_notes) && t >= d.seuil)]),
      ],
      if (d.etranger)
        Bloc(enfants: [
          TitrePartie(tr('Stage à l’étranger : critères renforcés'), petit: true),
          Text(
              d.score >= d.seuilEtranger && mobilite().keys.every((k) => _cochee(d, 'mobilite', k))
                  ? tr('Éligible à la sélection internationale.')
                  : tr('Pas encore éligible : il faut {n}/100 et tous les critères ci-dessous.', {'n': d.seuilEtranger}),
              style: context.corps.copyWith(color: c.ink2)),
          cases('mobilite', mobilite(), note),
        ]),
    ];
  }

  List<Widget> _pieces(DossierJury d) {
    final noms = {'identite': tr('Pièce d’identité'), 'statut_acad': tr('Statut académique'), 'releve': tr('Relevé de notes'), if (d.etranger || d.pieces['passeport'] != null) 'passeport': tr('Passeport'), 'cv': tr('CV')};
    final cv = d.cv;
    void voirCv() => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranApercuCv(cv!, titre: tr('CV du candidat'))));
    return [
      for (final e in noms.entries)
        () {
          final p = objet(d.pieces[e.key]), srv = entier(p['srv']), enLigne = p['online'] == true;
          if (p.isEmpty) return Bloc(marge: const EdgeInsets.all(12), enfants: [Row(spacing: 12, children: [Icone('x', couleur: context.c.ink3), Expanded(child: Text(tr('{x} : non fourni', {'x': e.value}), style: context.corps.copyWith(color: context.c.ink3)))])]);
          final pdf = texte(p['type']) == 'application/pdf';
          return Rangee(
              icone: pdf || enLigne ? 'book' : 'image',
              titre: e.value,
              detail: enLigne ? tr('CV STEP-Up en ligne') : [isole(texte(p['name'])), if (nombre(p['size']) > 0) poids(nombre(p['size']))].join(' · '),
              action: () {
                if (srv != null) {
                  ouvrirFichier(context, ref, chemin: '/cohorte/piece/$srv/', titre: e.value, nom: '${e.value} - ${d.nom}', pdf: pdf, protege: true);
                } else if (enLigne && cv != null) {
                  voirCv();
                } else {
                  dire(context, tr('Ce fichier n’est pas disponible.'));
                }
              });
        }(),
      if (cv != null && objet(d.pieces['cv'])['online'] != true) Bouton(tr('Voir le CV STEP-Up en ligne'), genre: Genre.secondaire, icone: 'eye', action: voirCv),
    ];
  }
}

/// Décision prise : qui, quand, score et motif.
class _Decision extends StatelessWidget {
  const _Decision(this.d);
  final DossierJury d;
  @override
  Widget build(BuildContext context) {
    final (etape, ton) = etapeJury(d.statut);
    final x = d.decision, score = x['score'];
    return Alerte([
      [etape, if (lireDate(x['at']) != null) jour(lireDate(x['at'])), if (texte(x['by']).isNotEmpty) isole(texte(x['by']))].join(' · '),
      if (score is num) tr('Score : {n}/100', {'n': points(score)}),
      if (d.motif.isNotEmpty) tr('Motif : {x}', {'x': isole(d.motif)}),
      if (d.statut == 'admis' && d.matricule.isNotEmpty) tr('Matricule : {x}', {'x': sens(d.matricule)}),
    ].join('\n'), ton: ton);
  }
}

/// Note d'un critère : curseur, et boutons au demi-point près. null : pas encore noté.
class _Note extends StatelessWidget {
  const _Note(this.x, this.valeur, this.change);
  final Critere x;
  final double? valeur;
  final ValueChanged<double?> change;
  @override
  Widget build(BuildContext context) {
    final c = context.c, v = valeur ?? 0, max = x.max.toDouble();
    return Bloc(ecart: 4, marge: const EdgeInsets.all(12), enfants: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
        Expanded(child: Text(x.nom, style: Textes.bodyStrong.copyWith(color: c.ink))),
        Text(valeur == null ? '– / ${x.max}' : '${points(v)} / ${x.max}', textDirection: TextDirection.ltr, style: Textes.subtitle.copyWith(color: valeur == null ? c.ink3 : c.action)),
      ]),
      Text(x.aide, style: Textes.caption.copyWith(color: c.ink3)),
      Row(children: [
        BoutonIcone('minus', libelle: tr('Retirer un demi-point : {x}', {'x': x.nom}), action: () => change((v - .5).clamp(0, max).toDouble())),
        Expanded(
            child: Slider(
                value: v.clamp(0, max).toDouble(),
                max: max,
                divisions: x.max * 2,
                // Seul le curseur se déplace : un toucher en faisant défiler la page ne change pas la note.
                allowedInteraction: SliderInteraction.slideThumb,
                activeColor: c.brandIndigo,
                inactiveColor: c.wash,
                label: points(v),
                semanticFormatterCallback: (n) => '${x.nom} : ${points(n)} / ${x.max}',
                onChanged: change)),
        BoutonIcone('plus', libelle: tr('Ajouter un demi-point : {x}', {'x': x.nom}), action: () => change((v + .5).clamp(0, max).toDouble())),
        // La place est gardée : la page ne bouge pas quand la note est posée.
        Visibility(visible: valeur != null, maintainSize: true, maintainAnimation: true, maintainState: true, child: BoutonIcone('x', libelle: tr('Effacer la note : {x}', {'x': x.nom}), couleur: c.ink3, action: () => change(null))),
      ]),
    ]);
  }
}
