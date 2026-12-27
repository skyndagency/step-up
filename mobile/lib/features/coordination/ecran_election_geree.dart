import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/envoi.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reference.dart';
import '../../core/session.dart';
import '../../core/telephone.dart';
import '../../design/apercu_pdf.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/fichier_serveur.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../activites/activites.dart' show quand;
import '../elections/ecran_election.dart' show PhotoCandidat;
import '../elections/elections.dart';
import '../elections/urne.dart';
import 'ecran_coordination.dart' show Chiffre;
import 'ecran_election_form.dart';
import 'ecran_elections_gestion.dart' show prochaineDate;
import 'elections_gestion.dart';
import 'motif.dart';

/// Une élection côté Coordination : aperçu, candidatures, codes, émargement, observateurs, urne et résultats.
class EcranElectionGeree extends ConsumerStatefulWidget {
  const EcranElectionGeree(this.id, {super.key});
  final String id;
  @override
  ConsumerState<EcranElectionGeree> createState() => _EcranElectionGereeState();
}

class _EcranElectionGereeState extends ConsumerState<EcranElectionGeree> {
  static const _pas = 40;
  final _q = TextEditingController(), _email = TextEditingController(), _nombre = TextEditingController(text: '50');
  String? _onglet;
  String _filtre = 'tous';
  int _montres = _pas;
  bool _envoi = false;

  @override
  void dispose() {
    _q.dispose();
    _email.dispose();
    _nombre.dispose();
    super.dispose();
  }

  String get _url => '/elections/admin/${widget.id}';

  /// Une action à la fois ; la fiche est relue ensuite.
  Future<bool> _faire(Future<dynamic> Function(Api api) envoi, {required bool Function(ElectionGeree) fait, String? dit}) async {
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider);
    setState(() => _envoi = true);
    try {
      await envoyer(() => envoi(api), fait: () async => fait(await lireElection(api, widget.id)));
      if (mounted && dit != null) dire(context, dit);
      return true;
    } on ErreurApi catch (e) {
      if (mounted) dire(context, messageErreur(e));
      return false;
    } finally {
      actualiserElections(k, widget.id);
      if (mounted) setState(() => _envoi = false);
    }
  }

  Future<void> _modifier(ElectionGeree e) async {
    final k = ProviderScope.containerOf(context, listen: false);
    var auditoires = k.read(electionsGestionProvider).value?.auditoires;
    if (auditoires == null) {
      setState(() => _envoi = true);
      try {
        auditoires = ElectionsGestion(await ref.read(apiProvider).get('/elections/admin/') as Json).auditoires;
      } on ErreurApi catch (x) {
        if (mounted) dire(context, messageErreur(x));
        return;
      } finally {
        if (mounted) setState(() => _envoi = false);
      }
    }
    if (mounted) await Navigator.of(context).push(MaterialPageRoute<String>(builder: (_) => EcranElectionForm(e: e, auditoires: auditoires!)));
  }

  Future<void> _cloturer(ElectionGeree e) async {
    if (!await confirmer(context, titre: tr('Clôturer le vote maintenant ?'), texte: tr('Plus personne ne pourra voter et les résultats sont publiés aussitôt. {v} électeur(s) sur {n} ont voté. Cette action est définitive.', {'v': e.votes, 'n': e.electeurs}), oui: tr('Clôturer et publier'), danger: true) || !mounted) return;
    if (await _faire((api) => api.patch('$_url/', {'action': 'cloturer'}), fait: (x) => x.phase == Phase.resultats, dit: tr('Vote clôturé : les résultats sont publiés.')) && mounted) setState(() => _onglet = 'urne');
  }

  Future<void> _retirerPoste(PosteGere p) async {
    if (!await confirmer(context, titre: tr('Retirer le poste « {x} » ?', {'x': isole(p.titre)}), texte: tr('Ses candidatures sont supprimées aussi : {n}. Cette action est définitive.', {'n': p.candidatures.length}), oui: tr('Retirer'), danger: true) || !mounted) return;
    await _faire((api) => api.supprimer('$_url/postes/${p.id}/'), fait: (x) => !x.postes.any((y) => y.id == p.id), dit: tr('Poste retiré.'));
  }

  Future<void> _observateur(String email, {bool retirer = false}) async {
    bool present(ElectionGeree x) => x.observateurs.any((o) => texte(o['email']).toLowerCase() == email.toLowerCase());
    if (await _faire((api) => api.post('$_url/observateurs/', {'email': email, if (retirer) 'remove': true}), fait: (x) => present(x) != retirer, dit: retirer ? tr('Observateur retiré.') : tr('Observateur ajouté. Il est prévenu.')) && !retirer) _email.clear();
  }

  Future<void> _nouveauJeton(Votant v) async {
    if (!await confirmer(context, titre: tr('Émettre un nouveau jeton ?'), texte: tr('{x} : l’ancien jeton ne fonctionnera plus. Le nouveau l’attend dans son module Élections.', {'x': isole(v.nom)}), oui: tr('Nouveau jeton')) || !mounted) return;
    // Rien ne dit si un jeton a été refait : sans réponse, on peut recommencer, seul le dernier compte.
    await _faire((api) => api.post('$_url/votants/${v.id}/jeton/'), fait: (_) => false, dit: tr('Nouveau jeton émis.'));
  }

  Future<void> _generer(ElectionGeree e) async {
    final n = int.tryParse(_nombre.text.trim()) ?? 0;
    if (n < 1 || n > 500) return dire(context, tr('Entre 1 et 500 codes à la fois.'));
    FocusManager.instance.primaryFocus?.unfocus();
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider);
    setState(() => _envoi = true);
    var faits = const <String>[];
    try {
      final avant = {for (final x in await lireCodes(api, e.id)) x.code};
      Future<bool> relire() async => (faits = [for (final x in await lireCodes(api, e.id)) if (!avant.contains(x.code)) x.code]).isNotEmpty;
      await envoyer(() async => faits = [for (final x in ((await api.post('$_url/codes/', {'count': n})) as Json)['made'] as List) '$x'], fait: relire);
    } on ErreurApi catch (x) {
      if (mounted) dire(context, messageErreur(x));
      return;
    } finally {
      k.invalidate(codesProvider(e.id));
      actualiserElections(k, e.id);
      if (mounted) setState(() => _envoi = false);
    }
    if (mounted) _imprimer(e, faits);
  }

  void _imprimer(ElectionGeree e, List<String> codes) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranPdf(titre: tr('Codes à imprimer'), fichier: 'Codes ${e.codeAcces}', faire: () async => (octets: await codesPdf(e, codes), avis: ''))));

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider);
    if (u == null) return const Scaffold();
    final gere = u.peut('coord.elec.manage');
    return PopScope(
        canPop: !_envoi,
        child: AbsorbPointer(
            absorbing: _envoi,
            child: EcranCharge<ElectionGeree>(
                etat: ref.watch(electionGereeProvider(widget.id)),
                titre: tr('Élection'),
                retour: () => context.canPop() ? context.pop() : context.go(R.electionsGestion),
                recharger: () {
                  ref.invalidate(electionsGestionProvider);
                  ref.invalidate(urneProvider(widget.id));
                  ref.invalidate(codesProvider(widget.id));
                  return ref.refresh(electionGereeProvider(widget.id).future);
                },
                pied: (e) => [if (gere && e.phase == Phase.vote && (_onglet ?? 'apercu') == 'apercu') Bouton(tr('Clôturer le vote'), genre: Genre.danger, action: () => _cloturer(e))],
                enfants: (e) {
                  final o = _onglet ?? (e.phase == Phase.resultats ? 'urne' : e.aValider > 0 && !e.figee ? 'candidats' : 'apercu');
                  return [
                    _entete(e),
                    Filtres(
                        options: {
                          'apercu': tr('Aperçu'),
                          'candidats': e.aValider > 0 && !e.figee ? '${tr('Candidatures')} (${e.aValider})' : tr('Candidatures'),
                          'codes': tr('Codes'),
                          'emargement': tr('Émargement'),
                          'observateurs': tr('Observateurs'),
                          'urne': e.phase == Phase.resultats ? tr('Résultats et urne') : tr('Urne'),
                        },
                        valeur: o,
                        change: (v) => setState(() {
                              _onglet = v;
                              _montres = _pas;
                            })),
                    if (_envoi) const LinearProgressIndicator(minHeight: 2),
                    ...switch (o) {
                      'candidats' => _candidats(e),
                      'codes' => _codes(e, gere),
                      'emargement' => _emargement(e, gere),
                      'observateurs' => _observateurs(e, gere),
                      'urne' => [if (e.resultats.isNotEmpty) Resultats(e), VueUrne(e.id)],
                      _ => _apercu(e, gere),
                    },
                  ];
                })));
  }

  Widget _entete(ElectionGeree e) {
    final (l, d) = prochaineDate(e);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
      Etiquette(e.phase.nom, ton: e.phase.ton),
      TitreEcran(e.titre, texte: tr(e.public)),
      Text('$l : ${quand(d)}', style: context.corps.copyWith(color: context.c.ink2)),
    ]);
  }

  List<Widget> _apercu(ElectionGeree e, bool gere) {
    final c = context.c, corps = context.corps.copyWith(color: c.ink2);
    Widget deux(Widget a, Widget b) => IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [Expanded(child: a), Expanded(child: b)]));
    final message = '${e.titre} : code d’accès ${e.codeAcces} (module Élections de STEP-Up)';
    return [
      if (!e.urneIntacte) Alerte(tr('Anomalie au bulletin n° {n}', {'n': e.rupture}), ton: Ton.erreur),
      Bloc(accent: true, enfants: [
        TitrePartie(tr('Code d’accès à distribuer'), petit: true),
        Text(e.codeAcces, textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: Textes.matricule.copyWith(fontSize: 22, height: 30 / 22, color: c.ink)),
        Text(tr('Les étudiants le saisissent une fois pour ouvrir l’élection.'), style: corps),
        Row(spacing: 8, children: [
          Expanded(
              child: Bouton(tr('Copier'), petit: true, genre: Genre.secondaire, action: () async {
            await Clipboard.setData(ClipboardData(text: message));
            if (mounted) dire(context, tr('Code copié'));
          })),
          Expanded(
              child: Bouton(tr('Partager'), icone: 'share', petit: true, genre: Genre.secondaire, action: () async {
            try {
              await SharePlus.instance.share(ShareParams(text: message, subject: e.titre));
            } catch (_) {
              if (mounted) dire(context, tr('Le partage n’a pas abouti.'));
            }
          })),
        ]),
      ]),
      Jauge(libelle: tr('Participation des électeurs enrôlés'), valeur: '${e.electeurs == 0 ? 0 : (100 * e.votes / e.electeurs).round()}\u00a0%', part: e.electeurs == 0 ? 0 : e.votes / e.electeurs),
      deux(Chiffre('${e.concernes ?? 0}', tr('Étudiants concernés')), Chiffre('${e.acces}', tr('Ont ouvert le module'))),
      deux(Chiffre('${e.electeurs}', tr('Électeurs enrôlés')), Chiffre('${e.bulletins}', tr('Bulletins dans l’urne'))),
      Recu([
        (tr('Ouverture du dépôt'), quand(e.debutDepot)),
        (tr('Fin du dépôt'), quand(e.finDepot)),
        (tr('Ouverture du vote'), quand(e.debutVote)),
        (tr('Clôture du vote'), quand(e.finVote)),
        (tr('Enrôlement'), e.gratuite ? tr('Gratuit') : e.prix),
        (tr('Codes utilisés'), sens('${e.codesUtilises} / ${e.codesFaits}')),
      ]),
      if (e.description.isNotEmpty) Text(e.description, style: corps),
      if (gere) Bouton(tr('Modifier l’élection'), icone: 'pen', genre: Genre.secondaire, action: () => _modifier(e)),
      TitrePartie(tr('Postes')),
      for (final p in e.postesGeres)
        Bloc(ecart: 8, enfants: [
          Text(p.titre, style: Textes.subtitle.copyWith(color: c.ink)),
          Text([p.sieges > 1 ? tr('{n} choix possibles', {'n': p.sieges}) : tr('Un seul choix'), p.blancPermis ? tr('vote blanc autorisé') : tr('sans vote blanc'), tr('{n} candidat(s) validé(s)', {'n': p.candidatures.where((x) => x.statut == 'approved').length})].join(' · '), style: Textes.caption.copyWith(color: c.ink3)),
          if (p.conditions.isEmpty) Text(tr('Aucune condition affichée'), style: corps) else for (final x in p.conditions) Text('• $x', style: corps),
          if (gere && !e.figee)
            Wrap(spacing: 8, runSpacing: 8, children: [
              Bouton(tr('Conditions'), icone: 'pen', petit: true, genre: Genre.secondaire, action: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranPoste(e, p: p)))),
              Bouton(tr('Retirer'), petit: true, genre: Genre.discret, action: () => _retirerPoste(p)),
            ]),
        ]),
      if (gere && !e.figee) Bouton(tr('Ajouter un poste'), icone: 'plus', petit: true, genre: Genre.secondaire, action: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranPoste(e)))),
      if (e.figee) Text(tr('Les postes et les candidatures sont figés depuis l’ouverture du vote.'), style: Textes.caption.copyWith(color: c.ink3)),
    ];
  }

  List<Widget> _candidats(ElectionGeree e) {
    final c = context.c;
    return [
      if (e.postesGeres.every((p) => p.candidatures.isEmpty)) EtatVide(icone: 'users', titre: tr('Aucune candidature'), texte: tr('Les étudiants déposent leur candidature pendant la période de dépôt.')),
      for (final p in e.postesGeres)
        if (p.candidatures.isNotEmpty) ...[
          TitrePartie(p.titre),
          for (final x in p.candidatures)
            Semantics(
                key: ValueKey(x.id),
                button: true,
                child: Material(
                    color: c.surface,
                    shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: c.line)),
                    child: InkWell(
                        borderRadius: rayon,
                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranCandidature(e.id, x.id))),
                        child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(spacing: 12, children: [
                              PhotoCandidat(e.id, x),
                              Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                                Text(x.nom, style: Textes.bodyStrong.copyWith(color: c.ink)),
                                if (x.slogan.isNotEmpty) Text('« ${x.slogan} »', maxLines: 2, overflow: TextOverflow.ellipsis, style: context.corps.copyWith(color: c.ink2)),
                                Etiquette(x.etat.$1, ton: x.etat.$2),
                              ])),
                              const Chevron(),
                            ]))))),
        ],
    ];
  }

  List<Widget> _codes(ElectionGeree e, bool gere) {
    final corps = context.corps.copyWith(color: context.c.ink2);
    return [
      Text([e.gratuite ? tr('L’enrôlement est gratuit : les codes sont facultatifs.') : tr('Prix d’un code : {x}.', {'x': sens(e.prix)}), tr('Chaque code sert une seule fois. Imprimez-les, découpez-les et remettez-les aux électeurs.')].join(' '), style: corps),
      if (e.codePaiement.isNotEmpty) Text(tr('Les électeurs peuvent aussi payer en ligne (activité {x}).', {'x': sens(e.codePaiement)}), style: corps),
      if (gere && e.phase != Phase.resultats) ...[
        Champ(tr('Nombre de codes'), controle: _nombre, clavier: TextInputType.number, aide: tr('Entre 1 et 500 à la fois.')),
        Bouton(tr('Générer et imprimer'), icone: 'key', action: () => _generer(e)),
      ],
      ...partie(ref.watch(codesProvider(e.id)), recharger: () => ref.refresh(codesProvider(e.id).future), (tous) {
        final libres = [for (final x in tous) if (!x.utilise) x.code];
        return [
          if (tous.isEmpty) EtatVide(icone: 'key', titre: tr('Aucun code pour le moment'), texte: tr('Les codes générés s’affichent ici.')),
          if (libres.isNotEmpty) Bouton(tr('Imprimer les {n} codes libres', {'n': libres.length}), icone: 'dl', genre: Genre.secondaire, action: () => _imprimer(e, libres)),
          if (tous.isNotEmpty)
            Bloc(ecart: 0, marge: const EdgeInsets.symmetric(horizontal: 16, vertical: 4), enfants: [
              for (final x in tous.take(_montres))
                Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(spacing: 8, children: [
                      Expanded(child: Text(x.code, textDirection: TextDirection.ltr, style: Textes.matricule.copyWith(fontSize: 14, color: x.utilise ? context.c.ink3 : context.c.ink))),
                      Etiquette(x.utilise ? tr('Utilisé') : tr('Libre'), ton: x.utilise ? Ton.info : Ton.ok),
                    ])),
            ]),
          if (tous.length > _montres) _suite(),
        ];
      }),
    ];
  }

  Widget _suite() => Bouton(tr('Afficher la suite'), genre: Genre.secondaire, action: () => setState(() => _montres += _pas));

  List<Widget> _emargement(ElectionGeree e, bool gere) {
    final c = context.c, tous = e.votants, q = _q.text.trim();
    final l = [for (final v in tous) if ((_filtre == 'tous' || v.aVote == (_filtre == 'oui')) && trouve(q, [v.nom, v.email])) v];
    return [
      Text(tr('Cette liste indique seulement qui a voté, jamais pour qui.'), style: context.corps.copyWith(color: c.ink2)),
      if (tous.isEmpty)
        EtatVide(icone: 'users', titre: tr('Aucun électeur enrôlé'), texte: tr('Les étudiants s’enrôlent depuis leur module Élections.'))
      else ...[
        Filtres(options: {'tous': '${tr('Tous')} (${tous.length})', 'oui': '${tr('Ont voté')} (${tous.where((v) => v.aVote).length})', 'non': '${tr('Pas encore')} (${tous.where((v) => !v.aVote).length})'}, valeur: _filtre, change: (v) => setState(() {
              _filtre = v;
              _montres = _pas;
            })),
        Champ(tr('Rechercher un électeur'), controle: _q, indice: tr('Nom ou e-mail'), icone: 'search', action: TextInputAction.search, change: (_) => setState(() => _montres = _pas)),
        if (l.isEmpty) EtatVide(icone: 'search', titre: tr('Aucun résultat'), texte: tr('Aucun électeur ne correspond dans cette liste.')),
      ],
      for (final v in l.take(_montres))
        Bloc(key: ValueKey(v.id), ecart: 4, marge: const EdgeInsets.all(12), enfants: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
            Expanded(child: Text(v.nom, style: Textes.bodyStrong.copyWith(color: c.ink))),
            Etiquette(v.aVote ? tr('A voté') : tr('Pas encore'), ton: v.aVote ? Ton.ok : Ton.info),
          ]),
          Text([v.email, tr(v.moyen), moment(v.enroleLe)].where((x) => x.isNotEmpty).join(' · '), style: Textes.caption.copyWith(color: c.ink3)),
          if (gere && !v.aVote && e.phase != Phase.resultats) Align(alignment: AlignmentDirectional.centerStart, child: Lien(tr('Nouveau jeton'), action: () => _nouveauJeton(v))),
        ]),
      if (l.length > _montres) _suite(),
    ];
  }

  List<Widget> _observateurs(ElectionGeree e, bool gere) {
    final c = context.c;
    return [
      Text(tr('Représentants des candidats, de l’établissement ou des étudiants : ils suivent la participation et l’intégrité de l’urne, sans rien pouvoir modifier.'), style: context.corps.copyWith(color: c.ink2)),
      if (e.observateurs.isEmpty) Text(tr('Aucun observateur.'), style: context.corps.copyWith(color: c.ink3)),
      for (final o in e.observateurs)
        Bloc(marge: const EdgeInsetsDirectional.only(start: 12), enfants: [
          Row(children: [
            Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(texte(o['name']), style: Textes.bodyStrong.copyWith(color: c.ink)), Text(texte(o['email']), style: Textes.caption.copyWith(color: c.ink3))]))),
            if (gere) BoutonIcone('x', libelle: tr('Retirer : {x}', {'x': texte(o['name'])}), couleur: c.ink3, action: () => _observateur(texte(o['email']), retirer: true)),
          ]),
        ]),
      if (gere) ...[
        Champ(tr('Ajouter un observateur'), controle: _email, clavier: TextInputType.emailAddress, indice: tr('E-mail de son compte STEP-Up'), change: (_) => setState(() {})),
        Bouton(tr('Ajouter'), icone: 'plus', petit: true, genre: Genre.secondaire, action: _email.text.contains('@') ? () => _observateur(_email.text.trim()) : null),
      ],
    ];
  }
}

/// Une candidature : ce que l'étudiant a écrit, les conditions à vérifier, puis valider ou refuser.
class EcranCandidature extends ConsumerStatefulWidget {
  const EcranCandidature(this.election, this.id, {super.key});
  final String election;
  final int id;
  @override
  ConsumerState<EcranCandidature> createState() => _EcranCandidatureState();
}

class _EcranCandidatureState extends ConsumerState<EcranCandidature> {
  bool _envoi = false;
  String _motif = '';
  String? _erreur;

  Future<void> _decider(CandidatureElection x, {required bool valide}) async {
    var note = '';
    if (valide) {
      if (!await confirmer(context, titre: tr('Valider cette candidature ?'), texte: tr('La page de {x} devient visible par les électeurs. L’étudiant est prévenu.', {'x': isole(x.nom)}), oui: tr('Valider'))) return;
    } else {
      note = _motif = await demanderMotif(context, initial: _motif, max: 300, titre: tr('Refuser cette candidature ?'), texte: tr('L’étudiant reçoit votre motif et dispose d’un délai pour corriger.'), oui: tr('Refuser et prévenir'), modeles: [tr('Photo peu lisible : ajoutez un portrait net.'), tr('Programme trop court ou incomplet.'), tr('Une condition du poste n’est pas remplie.'), tr('La vidéo du discours ne s’ouvre pas.')]) ?? '';
      if (note.isEmpty) return;
      if (note.length < 5) {
        if (mounted) setState(() => _erreur = tr('Motif trop court : 5 caractères au moins.'));
        return;
      }
    }
    if (!mounted) return;
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider), but = valide ? 'approved' : 'rejected';
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      await envoyer(() => api.post('/elections/admin/${widget.election}/candidats/${x.id}/', {'action': valide ? 'approve' : 'reject', 'note': note}), fait: () async {
        final lu = (await lireElection(api, widget.election)).dossier(x.id)?.$2;
        return lu?.statut == but && (valide || lu?.note == note);
      });
    } on ErreurApi catch (e) {
      actualiserElections(k, widget.election);
      if (mounted) {
        setState(() {
          _erreur = messageErreur(e);
          _envoi = false;
        });
      }
      return;
    } catch (_) {
      if (mounted) setState(() => _envoi = false);
      rethrow;
    }
    actualiserElections(k, widget.election);
    if (!mounted) return;
    dire(context, valide ? tr('Candidature validée.') : tr('Candidature refusée. L’étudiant est prévenu.'));
    fermer(context);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider), c = context.c, corps = context.corps.copyWith(color: c.ink);
    if (u == null) return const Scaffold();
    final promo = ref.watch(referenceProvider).value;
    return PopScope(
        canPop: !_envoi,
        child: AbsorbPointer(
            absorbing: _envoi,
            child: EcranCharge<ElectionGeree>(
                etat: ref.watch(electionGereeProvider(widget.election)),
                titre: tr('Candidature'),
                retour: () => Navigator.pop(context),
                recharger: () => ref.refresh(electionGereeProvider(widget.election).future),
                pied: (e) {
                  final x = e.dossier(widget.id)?.$2;
                  if (x == null || e.figee || x.statut == 'withdrawn' || !u.peut('coord.elec.manage')) return [if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur)];
                  return [
                    if (_envoi) const LinearProgressIndicator(minHeight: 2),
                    if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
                    if (x.statut != 'approved') Bouton(tr('Valider'), icone: 'check', action: () => _decider(x, valide: true)),
                    if (x.statut != 'rejected') Bouton(x.statut == 'approved' ? tr('Retirer la validation') : tr('Refuser'), genre: Genre.discret, action: () => _decider(x, valide: false)),
                  ];
                },
                enfants: (e) {
                  final d = e.dossier(widget.id);
                  if (d == null) return [EtatVide(icone: 'users', titre: tr('Candidature introuvable'), texte: tr('Elle a peut-être été supprimée avec son poste.'))];
                  final (p, x) = d;
                  final photo = '/elections/${e.id}/candidats/${x.id}/photo/';
                  return [
                    Center(child: x.photo ? Semantics(button: true, label: tr('Agrandir la photo'), child: InkWell(customBorder: const CircleBorder(), onTap: () => ouvrirFichier(context, ref, chemin: photo, titre: x.nom, nom: 'candidat-${x.id}.jpg', pdf: false), child: PhotoCandidat(e.id, x, taille: 128))) : PhotoCandidat(e.id, x, taille: 128)),
                    TitreEcran(x.nom, texte: [p.titre, if (x.universite.isNotEmpty) x.universite, if (x.promotion.isNotEmpty) promo?.nomPromotion(x.promotion) ?? x.promotion].join(' · ')),
                    Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(x.etat.$1, ton: x.etat.$2)),
                    if (x.note.isNotEmpty) Alerte(tr('Motif envoyé : {x}', {'x': isole(x.note)}), ton: Ton.erreur),
                    if (x.statut == 'rejected' && x.corrigerAvant.isNotEmpty) Text(x.modifiable ? tr('L’étudiant peut corriger jusqu’au {x}.', {'x': isole(moment(x.corrigerAvant))}) : tr('Délai de correction dépassé le {x}.', {'x': isole(moment(x.corrigerAvant))}), style: Textes.caption.copyWith(color: c.ink3)),
                    if (e.figee) Text(tr('Le vote a commencé : les candidatures sont figées.'), style: Textes.caption.copyWith(color: c.ink3)),
                    if (p.conditions.isNotEmpty) Bloc(ecart: 8, enfants: [TitrePartie(tr('Conditions à vérifier'), petit: true), for (final l in p.conditions) Text('• $l', style: corps)]),
                    if (x.slogan.isNotEmpty) Text('« ${x.slogan} »', style: Textes.subtitle.copyWith(color: c.action)),
                    if (x.video.isNotEmpty)
                      Bouton(tr('Regarder son discours'), icone: 'play', genre: Genre.secondaire, action: () async {
                        if (!await ouvrirDehors(Uri.parse('https://www.youtube.com/watch?v=${x.video}')) && context.mounted) dire(context, tr('Lien impossible à ouvrir.'));
                      }),
                    TitrePartie(tr('Programme')),
                    SelectionArea(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [for (final l in x.programme) Text(l, style: corps)])),
                    if (x.email.isNotEmpty) Recu([(tr('E-mail'), x.email)]),
                  ];
                })));
  }
}
