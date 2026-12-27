import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/envoi.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'auditoires_gestion.dart';
import 'motif.dart';

/// Auditoires de l'année : candidatures de chef, auditoires et leurs chefs, demandes en retard, clôture de l'année.
class EcranAuditoiresGestion extends ConsumerStatefulWidget {
  const EcranAuditoiresGestion({super.key});
  @override
  ConsumerState<EcranAuditoiresGestion> createState() => _EcranAuditoiresGestionState();
}

class _EcranAuditoiresGestionState extends ConsumerState<EcranAuditoiresGestion> {
  static const _pas = 40;
  final _q = TextEditingController();
  String? _vue;
  int _montres = _pas;
  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider);
    if (u == null) return const Scaffold();
    return EcranCharge<AuditoiresGestion>(
        etat: ref.watch(auditoiresGestionProvider),
        titre: tr('Auditoires'),
        retour: () => context.canPop() ? context.pop() : context.go(R.coord),
        recharger: () => ref.refresh(auditoiresGestionProvider.future),
        enfants: (g) {
          String avec(String t, int n) => n == 0 ? t : '$t ($n)';
          final v = _vue ?? (g.candidatures.isNotEmpty || g.auditoires.isEmpty ? 'candidatures' : 'auditoires');
          return [
            Text(tr('Année académique {x}', {'x': sens(g.annee)}), style: context.corps.copyWith(color: context.c.ink2)),
            Filtres(
                options: {
                  'candidatures': avec(tr('Candidatures CP'), g.candidatures.length),
                  'auditoires': avec(tr('Auditoires'), g.auditoires.length),
                  'retards': avec(tr('Demandes en retard'), g.retards.length),
                  if (u.peut('coord.aud.close') || g.historique.isNotEmpty) 'annee': tr('Fin d’année'),
                },
                valeur: v,
                change: (x) => setState(() {
                      _vue = x;
                      _montres = _pas;
                    })),
            ...switch (v) {
              'auditoires' => _auditoires(g),
              'retards' => _retards(g),
              'annee' => _annee(g, u.peut('coord.aud.close')),
              _ => _candidatures(g),
            },
          ];
        });
  }

  List<Widget> _candidatures(AuditoiresGestion g) => [
        if (g.candidatures.isEmpty) EtatVide(icone: 'check', ton: Ton.ok, titre: tr('Aucune candidature en attente'), texte: tr('Les étudiants qui veulent devenir chef de promotion (CP) apparaissent ici.')),
        for (final x in g.candidatures) Rangee(key: ValueKey(x.id), icone: 'user', titre: x.nom, detail: [x.promotion, moment(x.date)].join(' · '), action: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranCandidatureChef(x)))),
      ];

  List<Widget> _auditoires(AuditoiresGestion g) {
    final q = _q.text.trim(), l = [for (final a in g.auditoires) if (trouve(q, [a.nom, a.universite, a.chef], [a.matriculeChef])) a];
    return [
      if (g.auditoires.isEmpty)
        EtatVide(icone: 'users', titre: tr('Aucun auditoire cette année'), texte: tr('Un auditoire s’ouvre quand vous validez la candidature de son chef.'))
      else
        Champ(tr('Rechercher un auditoire'), controle: _q, indice: tr('Promotion, université, chef ou matricule'), icone: 'search', action: TextInputAction.search, change: (_) => setState(() => _montres = _pas)),
      if (g.auditoires.isNotEmpty && l.isEmpty) EtatVide(icone: 'search', titre: tr('Aucun résultat'), texte: tr('Aucun auditoire ne correspond.')),
      for (final a in l.take(_montres))
        Rangee(
            key: ValueKey(a.id),
            icone: 'users',
            titre: a.nom,
            detail: [a.universite, a.chef.isEmpty ? tr('Sans chef') : tr('CP : {x}', {'x': isole(a.chef)}), tr('{n} membre(s)', {'n': a.membres}), if (a.demandes > 0) tr('{n} demande(s) en attente', {'n': a.demandes})].join(' · '),
            action: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranAuditoireGere(a.id)))),
      if (l.length > _montres) Bouton(tr('Afficher la suite'), genre: Genre.secondaire, action: () => setState(() => _montres += _pas)),
    ];
  }

  List<Widget> _retards(AuditoiresGestion g) => [
        Text(tr('Demandes d’adhésion restées 14 jours sans réponse. Contactez le chef, ou remplacez-le depuis la fiche de l’auditoire.'), style: context.corps.copyWith(color: context.c.ink2)),
        if (g.retards.isEmpty) EtatVide(icone: 'check', ton: Ton.ok, titre: tr('Aucune demande en retard'), texte: tr('Les chefs de promotion répondent à temps.')),
        for (final r in g.retards)
          Bloc(ecart: 4, marge: const EdgeInsets.all(12), enfants: [
            Text(texte(r['student']), style: Textes.bodyStrong.copyWith(color: context.c.ink)),
            Text(texte(r['auditoire']), style: context.corps.copyWith(color: context.c.ink2)),
            Text([if (texte(r['chef']).isEmpty) tr('Sans chef') else tr('CP : {x}', {'x': isole(texte(r['chef']))}), tr('Demande du {x}', {'x': isole(moment(r['created_at']))})].join(' · '), style: Textes.caption.copyWith(color: context.c.ink3)),
          ]),
      ];

  List<Widget> _annee(AuditoiresGestion g, bool droit) => [
        if (droit) ...[
          Text(tr('En fin d’année, la clôture vide les auditoires et ouvre l’année suivante. Les étudiants confirment alors leur nouvelle promotion.'), style: context.corps.copyWith(color: context.c.ink2)),
          Bouton(tr('Préparer la clôture de l’année'), genre: Genre.secondaire, action: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranClotureAnnee(g)))),
        ],
        if (g.historique.isNotEmpty) TitrePartie(tr('Années clôturées')),
        for (final h in g.historique)
          Bloc(ecart: 4, marge: const EdgeInsets.all(12), enfants: [
            Text(texte(h['label']), textDirection: TextDirection.ltr, style: Textes.bodyStrong.copyWith(color: context.c.ink)),
            Text(tr('Clôturée le {x}', {'x': isole(moment(h['closed_at']))}), style: Textes.caption.copyWith(color: context.c.ink3)),
            Text(_resume(nombre(objet(h['summary'])['auditoires']), nombre(objet(h['summary'])['membres']), nombre(objet(h['summary'])['communiques'])), style: context.corps.copyWith(color: context.c.ink2)),
          ]),
      ];
}

String _resume(int a, int m, int c) => tr('{a} auditoire(s) · {m} membre(s) · {c} communiqué(s)', {'a': a, 'm': m, 'c': c});

/// Candidature de chef de promotion : la motivation, puis valider ou refuser.
class EcranCandidatureChef extends ConsumerStatefulWidget {
  const EcranCandidatureChef(this.x, {super.key});
  final CandidatureChef x;
  @override
  ConsumerState<EcranCandidatureChef> createState() => _EcranCandidatureChefState();
}

class _EcranCandidatureChefState extends ConsumerState<EcranCandidatureChef> {
  bool _envoi = false;
  String _motif = '';
  String? _erreur;

  Future<void> _decider({required bool valide}) async {
    final x = widget.x;
    if (valide) {
      if (!await confirmer(context, titre: tr('Nommer {x} chef de promotion ?', {'x': isole(x.nom)}), texte: tr('Son auditoire s’ouvre et son inscription est confirmée. L’étudiant est prévenu.'), oui: tr('Valider'))) return;
    } else {
      _motif = await demanderMotif(context, initial: _motif, max: 300, titre: tr('Refuser cette candidature ?'), texte: tr('L’étudiant reçoit votre motif.'), oui: tr('Refuser et prévenir'), modeles: [tr('La promotion a déjà un chef.'), tr('Motivation trop courte ou peu claire.'), tr('Profil de promotion à corriger avant de postuler.')]) ?? '';
      if (_motif.isEmpty) return;
    }
    if (mounted) await _envoyer({'approve': valide, if (!valide) 'note': _motif}, valide);
  }

  Future<void> _envoyer(Json corps, bool valide) async {
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider), x = widget.x;
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      await envoyer(() => api.post('/auditoires/admin/candidatures/${x.id}/', corps), fait: () async {
        final g = await lireAuditoires(api);
        // Traitée, et dans le sens demandé : un collègue a pu décider autrement entre-temps.
        return !g.candidatures.any((y) => y.id == x.id) && (g.auditoires.any((a) => a.matriculeChef.isNotEmpty && a.matriculeChef == x.matricule) == valide);
      });
    } on ErreurApi catch (e) {
      k.invalidate(auditoiresGestionProvider);
      if (!mounted) return;
      setState(() => _envoi = false);
      if (e.code == 409 && corps['replace'] == null) {
        // La promotion a déjà un chef : le serveur demande de confirmer le remplacement.
        if (await confirmer(context, titre: tr('Remplacer le chef actuel ?'), texte: '${tr(e.message)}\n${tr('L’ancien chef redevient simple membre.')}', oui: tr('Remplacer'), danger: true) && mounted) await _envoyer({...corps, 'replace': true}, valide);
        return;
      }
      setState(() => _erreur = messageErreur(e));
      return;
    } catch (_) {
      if (mounted) setState(() => _envoi = false);
      rethrow;
    }
    k.invalidate(auditoiresGestionProvider);
    if (!mounted) return;
    dire(context, valide ? tr('Chef de promotion nommé.') : tr('Candidature refusée. L’étudiant est prévenu.'));
    fermer(context);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final x = widget.x, gere = ref.watch(moiProvider)?.peut('coord.aud.chefs') ?? false;
    return PopScope(
        canPop: !_envoi,
        child: AbsorbPointer(
            absorbing: _envoi,
            child: Ecran(
                barre: Barre(tr('Candidature CP'), retour: () => Navigator.pop(context)),
                ecart: 16,
                pied: [
                  if (_envoi) const LinearProgressIndicator(minHeight: 2),
                  if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
                  if (gere) ...[Bouton(tr('Nommer chef de promotion'), icone: 'check', action: () => _decider(valide: true)), Bouton(tr('Refuser'), genre: Genre.discret, action: () => _decider(valide: false))],
                ],
                enfants: [
                  TitreEcran(x.nom, texte: x.promotion),
                  Recu([(tr('Matricule'), x.matricule), (tr('E-mail'), x.email), (tr('Reçue le'), moment(x.date))], mono: {tr('Matricule')}),
                  TitrePartie(tr('Motivation')),
                  Text(x.motivation.isEmpty ? tr('Aucune motivation écrite.') : x.motivation, style: context.corps.copyWith(color: x.motivation.isEmpty ? context.c.ink3 : context.c.ink)),
                ])));
  }
}

/// Un auditoire : chef, adjoints, membres, et remplacement du chef.
class EcranAuditoireGere extends ConsumerStatefulWidget {
  const EcranAuditoireGere(this.id, {super.key});
  final int id;
  @override
  ConsumerState<EcranAuditoireGere> createState() => _EcranAuditoireGereState();
}

class _EcranAuditoireGereState extends ConsumerState<EcranAuditoireGere> {
  final _matricule = TextEditingController();
  bool _envoi = false;
  String? _erreur;
  @override
  void dispose() {
    _matricule.dispose();
    super.dispose();
  }

  Future<void> _nommer(AuditoireGere a) async {
    final m = _matricule.text.trim().toUpperCase();
    FocusManager.instance.primaryFocus?.unfocus();
    if (m == a.matriculeChef.toUpperCase()) return setState(() => _erreur = tr('Cette personne est déjà le chef.'));
    if (!await confirmer(context, titre: a.chef.isEmpty ? tr('Nommer ce chef de promotion ?') : tr('Remplacer {x} ?', {'x': isole(a.chef)}), texte: a.chef.isEmpty ? tr('L’étudiant au matricule {m} devient chef et reçoit une notification.', {'m': sens(m)}) : tr('L’étudiant au matricule {m} devient chef et reçoit une notification. L’ancien chef redevient simple membre.', {'m': sens(m)}), oui: a.chef.isEmpty ? tr('Nommer') : tr('Remplacer'), danger: a.chef.isNotEmpty) || !mounted) return;
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider);
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      await envoyer(() => api.post('/auditoires/admin/auditoires/${a.id}/chef/', {'matricule': m}), fait: () async => (await lireAuditoires(api)).auditoires.any((x) => x.id == a.id && x.matriculeChef.toUpperCase() == m));
      if (mounted) {
        _matricule.clear();
        dire(context, tr('Chef de promotion nommé.'));
      }
    } on ErreurApi catch (e) {
      if (mounted) setState(() => _erreur = messageErreur(e));
    } finally {
      k.invalidate(auditoiresGestionProvider);
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final gere = ref.watch(moiProvider)?.peut('coord.aud.chefs') ?? false;
    return PopScope(
        canPop: !_envoi,
        child: AbsorbPointer(
            absorbing: _envoi,
            child: EcranCharge<AuditoiresGestion>(
                etat: ref.watch(auditoiresGestionProvider),
                titre: tr('Auditoire'),
                retour: () => Navigator.pop(context),
                recharger: () => ref.refresh(auditoiresGestionProvider.future),
                enfants: (g) {
                  final a = g.auditoires.where((x) => x.id == widget.id).firstOrNull;
                  if (a == null) return [EtatVide(icone: 'users', titre: tr('Auditoire introuvable'), texte: tr('Il a peut-être été fermé avec l’année académique.'))];
                  return [
                    TitreEcran(a.nom, texte: a.universite),
                    Recu([
                      (tr('Chef de promotion'), a.chef.isEmpty ? tr('Sans chef') : a.chef),
                      if (a.matriculeChef.isNotEmpty) (tr('Matricule'), a.matriculeChef),
                      if (a.adjoints.isNotEmpty) (tr('Adjoints'), a.adjoints.join('\n')),
                      (tr('Membres'), '${a.membres}'),
                      (tr('Demandes en attente'), '${a.demandes}'),
                    ], mono: {tr('Matricule')}),
                    if (gere) ...[
                      TitrePartie(a.chef.isEmpty ? tr('Nommer un chef') : tr('Remplacer le chef')),
                      Text(tr('En cas d’abandon ou d’abus. Le nouveau chef doit appartenir à cette promotion.'), style: context.corps.copyWith(color: context.c.ink2)),
                      Champ(tr('Matricule du nouveau chef'), controle: _matricule, indice: 'ETU-26-1234567-X', capitales: TextCapitalization.characters, erreur: _erreur, change: (_) => setState(() => _erreur = null)),
                      if (_envoi) const LinearProgressIndicator(minHeight: 2),
                      Bouton(a.chef.isEmpty ? tr('Nommer') : tr('Remplacer le chef'), genre: Genre.secondaire, action: _matricule.text.trim().length < 5 ? null : () => _nommer(a)),
                    ],
                  ];
                })));
  }
}

/// Clôture de l'année : tout est effacé, donc la personne retape l'année avant de confirmer.
class EcranClotureAnnee extends ConsumerStatefulWidget {
  const EcranClotureAnnee(this.g, {super.key});
  final AuditoiresGestion g;
  @override
  ConsumerState<EcranClotureAnnee> createState() => _EcranClotureAnneeState();
}

class _EcranClotureAnneeState extends ConsumerState<EcranClotureAnnee> {
  final _saisie = TextEditingController();
  bool _envoi = false, _perdu = false;
  String? _erreur;
  @override
  void dispose() {
    _saisie.dispose();
    super.dispose();
  }

  Future<void> _cloturer() async {
    final annee = widget.g.annee;
    if (!await confirmer(context, titre: tr('Effacer les auditoires de {x} ?', {'x': sens(annee)}), texte: tr('Dernière confirmation : rien ne pourra être récupéré. Tous les étudiants sont prévenus de la nouvelle année.'), oui: tr('Clôturer définitivement'), danger: true) || !mounted) return;
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider);
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      // L'année envoyée n'est acceptée que si elle est encore ouverte : un second envoi ne ferme jamais la suivante.
      // Premier envoi resté sans réponse : l'année est peut-être déjà fermée.
      Future<bool> fermee() async => (await lireAuditoires(api)).annee != annee;
      if (!_perdu || !await fermee()) await envoyer(() => api.post('/auditoires/admin/closure/', {'confirm': annee}), fait: fermee);
    } on ErreurApi catch (e) {
      k.invalidate(auditoiresGestionProvider);
      _perdu = _perdu || incertain(e);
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
    k.invalidate(auditoiresGestionProvider);
    if (!mounted) return;
    dire(context, tr('Année {x} clôturée.', {'x': sens(annee)}));
    fermer(context);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final g = widget.g, c = g.cloture;
    return PopScope(
        canPop: !_envoi,
        child: AbsorbPointer(
            absorbing: _envoi,
            child: Ecran(
                barre: Barre(tr('Clôture de l’année'), retour: () => Navigator.pop(context)),
                ecart: 16,
                pied: [
                  if (_envoi) const LinearProgressIndicator(minHeight: 2),
                  if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
                  Bouton(tr('Clôturer l’année {x}', {'x': sens(g.annee)}), genre: Genre.danger, action: _saisie.text.trim() == g.annee ? _cloturer : null),
                ],
                enfants: [
                  TitreEcran(tr('Année académique {x}', {'x': sens(g.annee)}), texte: _resume(nombre(c['auditoires']), nombre(c['members']), nombre(c['communiques']))),
                  Alerte(tr('Tout ce contenu est supprimé pour toujours : auditoires, membres, demandes, communiqués et fichiers.'), ton: Ton.erreur),
                  Text(tr('Les chefs de promotion perdent leur rôle et une nouvelle année s’ouvre. Les comptes et les matricules ne changent pas.'), style: context.corps.copyWith(color: context.c.ink2)),
                  Champ(tr('Pour confirmer, écrivez {x}', {'x': sens(g.annee)}), controle: _saisie, indice: g.annee, clavier: TextInputType.datetime, change: (_) => setState(() {})),
                ])));
  }
}
