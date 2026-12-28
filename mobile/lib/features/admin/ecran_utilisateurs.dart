import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/config.dart';
import '../../core/envoi.dart';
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
import '../coordination/equipe.dart' show tachesDuRole;
import '../points/gestion/gestion.dart' show agir, corpsTexte, gestionProvider, joint, ouvrirPage, petitTexte;

const cheminComptes = '/auth/admin/users/';

Map<String, String> roles() => {'etudiant': tr('Étudiant'), 'entreprise': tr('Entreprise'), 'universite': tr('Université'), 'coordination': tr('Coordination'), 'superadmin': tr('Administrateur')};
(String, Ton) nomStatut(String s) => switch (s) { 'actif' => (tr('Actif'), Ton.ok), 'en_attente' => (tr('En attente'), Ton.attente), _ => (tr('Suspendu'), Ton.erreur) };
String _nom(Json u) => '${texte(u['first_name'])} ${texte(u['last_name'])}'.trim();

/// Comptes de la plateforme : retrouver, valider, suspendre, corriger, créer.
class EcranUtilisateurs extends ConsumerStatefulWidget {
  const EcranUtilisateurs({super.key});
  @override
  ConsumerState<EcranUtilisateurs> createState() => _EcranUtilisateursState();
}

class _EcranUtilisateursState extends ConsumerState<EcranUtilisateurs> {
  final _q = TextEditingController();
  Timer? _attente;
  String _cherche = '', _role = '', _statut = '';
  int _page = 1;

  @override
  void dispose() {
    _attente?.cancel();
    _q.dispose();
    super.dispose();
  }

  void _pose(VoidCallback f) => setState(() {
        f();
        _page = 1;
      });

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider), noms = roles();
    final chemin = '$cheminComptes?${Uri(queryParameters: {'page': '$_page', if (_cherche.isNotEmpty) 'q': _cherche, if (_role.isNotEmpty) 'role': _role, if (_statut.isNotEmpty) 'statut': _statut}).query}';
    final etat = ref.watch(gestionProvider(chemin));
    // Les filtres restent en place pendant une recherche : seule la liste attend.
    return Ecran(
        barre: Barre(tr('Utilisateurs'), retour: () => context.canPop() ? context.pop() : context.go(R.coord)),
        ecart: 12,
        rafraichir: () => ref.refresh(gestionProvider(chemin).future).then<void>((_) {}, onError: (_) {}),
        pied: [if (u?.peut('admin.users.edit') ?? false) Bouton(tr('Créer un compte'), icone: 'plus', action: () => ouvrirPage(context, const FormulaireCompte()))],
        enfants: [
          Champ(tr('Rechercher un compte'), controle: _q, icone: 'search', indice: tr('Nom, e-mail ou organisation'), action: TextInputAction.search, change: (v) {
            _attente?.cancel();
            _attente = Timer(const Duration(milliseconds: 400), () {
              if (mounted) _pose(() => _cherche = v.trim());
            });
          }),
          Filtres(options: {'': tr('Tous les rôles'), ...noms}, valeur: _role, change: (v) => _pose(() => _role = v)),
          Filtres(options: {'': tr('Tous'), 'actif': tr('Actifs'), 'en_attente': tr('En attente'), 'suspendu': tr('Suspendus')}, valeur: _statut, change: (v) => _pose(() => _statut = v)),
          ...switch (etat) {
            AsyncValue(hasValue: true, :final value) => () {
                final d = objet(value), l = liste(d['results']);
                return [
                  petitTexte(context, tr('Comptes : {n}', {'n': nombre(d['count'])})),
                  if (l.isEmpty) EtatVide(icone: 'users', titre: tr('Aucun compte ne correspond'), texte: tr('Essayez un autre mot ou un autre filtre.')),
                  for (final x in l)
                    Rangee(key: ValueKey(x['id']), icone: x['role'] == 'etudiant' ? 'user' : 'users', titre: _nom(x), detail: joint([noms[x['role']], if (x['statut'] != 'actif') nomStatut(texte(x['statut'])).$1, texte(x['organisation']).isEmpty ? texte(x['universite']) : texte(x['organisation']), sens(texte(x['email']))]), action: () => ouvrirPage(context, EcranFicheCompte(nombre(x['id'])))),
                  if (d['next'] != null || _page > 1)
                    Row(spacing: 8, children: [
                      Expanded(child: Bouton(tr('Précédents'), petit: true, genre: Genre.secondaire, action: _page > 1 ? () => setState(() => _page--) : null)),
                      Expanded(child: Bouton(tr('Suivants'), petit: true, genre: Genre.secondaire, action: d['next'] != null ? () => setState(() => _page++) : null)),
                    ]),
                ];
              }(),
            AsyncValue(hasError: true, isLoading: false, :final error) => [Alerte(messageErreur(error), ton: Ton.erreur), Bouton(tr('Réessayer'), genre: Genre.secondaire, action: () => ref.invalidate(gestionProvider(chemin)))],
            _ => const [Squelette(hauteur: 260)],
          },
        ]);
  }
}

/// La fiche d'un compte et les actions permises.
class EcranFicheCompte extends ConsumerWidget {
  const EcranFicheCompte(this.id, {super.key});
  final int id;
  String get _chemin => '$cheminComptes$id/';

  Future<void> _statut(BuildContext context, WidgetRef ref, String nom, String statut) async {
    final suspend = statut == 'suspendu';
    if (!await confirmer(context, titre: suspend ? tr('Suspendre {x} ?', {'x': isole(nom)}) : tr('Activer {x} ?', {'x': isole(nom)}), texte: suspend ? tr('Ses connexions sont coupées tout de suite. Ses données restent.') : tr('Cette personne pourra se connecter.'), oui: suspend ? tr('Suspendre') : tr('Activer'), danger: suspend)) return;
    if (context.mounted) await agir(context, ref, (api) => api.patch(_chemin, {'statut': statut}), dit: suspend ? tr('Compte suspendu') : tr('Compte activé'));
  }

  Future<void> _supprimer(BuildContext context, WidgetRef ref, String nom) async {
    if (!await confirmer(context, titre: tr('Supprimer définitivement ce compte ?'), texte: tr('Le compte de {x} et ses données sont effacés. Cette action ne se défait pas.', {'x': isole(nom)}), oui: tr('Supprimer définitivement'), danger: true)) return;
    if (context.mounted && await agir(context, ref, (api) => api.supprimer(_chemin), dit: tr('Compte supprimé')) && context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(langueProvider);
    final moi = ref.watch(moiProvider), r = ref.watch(referenceProvider).value;
    return EcranCharge<Object?>(
        etat: ref.watch(gestionProvider(_chemin)),
        titre: tr('Compte'),
        retour: () => Navigator.pop(context),
        recharger: () => ref.refresh(gestionProvider(_chemin).future),
        enfants: (d) {
          final (s, ton) = nomStatut(texte(objet(d)['statut']));
          final x = objet(d), nom = _nom(x), statut = texte(x['statut']), autre = moi != null && moi.id != id;
          return [
            Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
              Wrap(spacing: 8, runSpacing: 4, children: [Etiquette(s, ton: ton), Etiquette(roles()[x['role']] ?? texte(x['role']))]),
              Semantics(header: true, child: Text(nom, style: Textes.titleLg.copyWith(color: context.c.ink))),
              SelectableText(texte(x['email']), textDirection: TextDirection.ltr, style: context.corps.copyWith(color: context.c.ink2)),
            ]),
            Recu([
              if (texte(x['organisation']).isNotEmpty) (tr('Organisation'), texte(x['organisation'])),
              if (texte(x['universite']).isNotEmpty) (tr('Université'), texte(x['universite'])),
              if (texte(x['filiere']).isNotEmpty) (tr('Filière'), texte(x['filiere'])),
              if (texte(x['matricule']).isNotEmpty) (tr('Matricule'), sens(texte(x['matricule']))),
              if (texte(x['telephone']).isNotEmpty) (tr('Téléphone'), '\u2066${texte(x['telephone'])}\u2069'),
              if (texte(x['ville']).isNotEmpty) (tr('Ville'), joint([texte(x['ville']), r?.nomPays(texte(x['pays']))])),
              if (texte(x['team_owner_email']).isNotEmpty) (tr('Membre de l’équipe de'), sens(texte(x['team_owner_email']))),
              if (texte(x['fonction']).isNotEmpty) (tr('Fonction'), texte(x['fonction'])),
              (tr('Inscription'), jour(lireDate(x['date_joined']))),
              (tr('Dernière connexion'), x['last_login'] == null ? tr('Jamais connecté') : jour(lireDate(x['last_login']))),
            ]),
            if (moi != null && moi.peut('admin.users.edit')) Bouton(tr('Modifier'), icone: 'pen', genre: Genre.secondaire, action: () => ouvrirPage(context, FormulaireCompte(compte: x))),
            if (autre && moi.peut('admin.users.status')) statut == 'actif' ? Bouton(tr('Suspendre'), genre: Genre.secondaire, icone: 'pause', action: () => _statut(context, ref, nom, 'suspendu')) : Bouton(statut == 'en_attente' ? tr('Valider le compte') : tr('Réactiver'), icone: 'check', action: () => _statut(context, ref, nom, 'actif')),
            if (autre && moi.peut('admin.users.edit')) Rangee(icone: 'sliders', titre: tr('Tâches autorisées'), detail: (x['disabled_tasks'] as List? ?? const []).isEmpty ? tr('Toutes les tâches de son rôle') : tr('Tâches suspendues : {n}', {'n': (x['disabled_tasks'] as List).length}), action: () => ouvrirPage(context, EcranTachesCompte(x))),
            if (moi != null && moi.peut('admin.sec.unlock')) Bouton(tr('Débloquer après trop d’essais'), genre: Genre.discret, action: () => agir(context, ref, (api) => api.post('${_chemin}unlock/'), dit: tr('Compte débloqué'))),
            if (autre && moi.peut('admin.users.delete')) Bouton(tr('Supprimer définitivement'), genre: Genre.discret, icone: 'trash', action: () => _supprimer(context, ref, nom)),
          ];
        });
  }
}

/// Tâches d'un compte : une tâche retirée disparaît de ses menus et le serveur refuse l'action.
class EcranTachesCompte extends ConsumerStatefulWidget {
  const EcranTachesCompte(this.compte, {super.key});
  final Json compte;
  @override
  ConsumerState<EcranTachesCompte> createState() => _EcranTachesCompteState();
}

class _EcranTachesCompteState extends ConsumerState<EcranTachesCompte> {
  late final _retirees = {for (final t in widget.compte['disabled_tasks'] as List? ?? const []) '$t'};
  late final _avant = {..._retirees};
  bool _envoi = false;

  Future<void> _enregistrer() async {
    setState(() => _envoi = true);
    final ok = await agir(context, ref, (api) => api.patch('$cheminComptes${widget.compte['id']}/', {'disabled_tasks': [..._retirees]}), dit: tr('Tâches enregistrées'));
    if (!mounted) return;
    setState(() => _envoi = false);
    if (ok) fermer(context);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final role = texte(widget.compte['role']), groupes = tachesDuRole(role);
    return EcranFormulaire(
        titre: tr('Tâches autorisées'),
        modifie: () => _retirees.length != _avant.length || !_retirees.containsAll(_avant),
        envoi: _envoi,
        boutons: [Bouton(tr('Enregistrer'), icone: 'check', action: _enregistrer)],
        enfants: [
          TitreEcran(_nom(widget.compte), texte: tr('Décochez une tâche pour la suspendre : elle disparaît de ses menus et le serveur refuse l’action. Exemple : défaut de paiement.')),
          if (_retirees.isNotEmpty) Bouton(tr('Tout rétablir'), genre: Genre.secondaire, petit: true, action: () => setState(_retirees.clear)),
          for (final (nom, taches) in groupes)
            Bloc(ecart: 4, enfants: [
              TitrePartie(nom, petit: true),
              for (final (id, libelle) in taches) Coche(libelle, valeur: !_retirees.contains(id), change: (v) => setState(() => v ? _retirees.remove(id) : _retirees.add(id))),
            ]),
        ]);
  }
}

/// Créer un compte (mot de passe provisoire montré une fois) ou corriger un compte.
class FormulaireCompte extends ConsumerStatefulWidget {
  const FormulaireCompte({super.key, this.compte});
  final Json? compte;
  @override
  ConsumerState<FormulaireCompte> createState() => _FormulaireCompteState();
}

class _FormulaireCompteState extends ConsumerState<FormulaireCompte> {
  late final Json _c = widget.compte ?? const {};
  late final _champs = {for (final k in const ['email', 'first_name', 'last_name', 'organisation', 'telephone', 'adresse', 'ville']) k: TextEditingController(text: texte(_c[k]))};
  late String _role = widget.compte == null ? '' : texte(_c['role']);
  bool _touche = false, _envoi = false;
  Map<String, String> _erreurs = const {};
  String? _erreur;

  bool get _nouveau => widget.compte == null;

  @override
  void dispose() {
    for (final t in _champs.values) {
      t.dispose();
    }
    super.dispose();
  }

  String _v(String k) => _champs[k]!.text.trim();

  Future<void> _enregistrer() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final org = _role == 'entreprise' || _role == 'universite';
    final fautes = {
      if (_nouveau && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_v('email'))) 'email': tr('Adresse e-mail invalide.'),
      for (final k in ['first_name', 'last_name', if (org) 'organisation']) if (_v(k).isEmpty) k: tr('À compléter.'),
    };
    setState(() {
      _erreurs = fautes;
      _erreur = _role.isEmpty ? tr('Choisissez un rôle.') : fautes.isEmpty ? null : tr('Corrigez les champs signalés.');
    });
    if (_erreur != null) return;
    if (!_nouveau && _role != texte(_c['role']) && !await confirmer(context, titre: tr('Changer le rôle de ce compte ?'), texte: tr('Il devient : {x}. La personne voit un autre espace et ses tâches reviennent aux réglages d’origine.', {'x': roles()[_role] ?? ''}), oui: tr('Changer le rôle'), danger: true)) return;
    if (!mounted) return;
    setState(() => _envoi = true);
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider);
    final corps = {for (final k in _champs.keys) if (k != 'email') k: _v(k), if (_nouveau) 'email': _v('email').toLowerCase(), if (_nouveau && _role == 'universite') 'universite': _v('organisation'), if (_nouveau || _role != texte(_c['role'])) 'role': _role};
    Object? r;
    try {
      r = _nouveau ? await api.post(cheminComptes, corps) : await api.patch('$cheminComptes${_c['id']}/', corps);
    } on ErreurApi catch (e) {
      if (mounted) {
        setState(() {
          _envoi = false;
          _erreurs = {for (final x in e.champs.entries) x.key: tr(x.value)};
          _erreur = messageEnvoi(e);
        });
      }
      return;
    }
    k.invalidate(gestionProvider);
    if (!mounted) return;
    if (_nouveau) {
      Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => _CompteCree(objet(r))));
    } else {
      dire(context, tr('Compte enregistré'));
      fermer(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    Widget champ(String k, String libelle, {bool facultatif = false, TextInputType? clavier, TextCapitalization capitales = TextCapitalization.words}) => Champ(libelle, controle: _champs[k]!, erreur: _erreurs[k], facultatif: facultatif, clavier: clavier, capitales: capitales, change: (_) => _touche = true);
    final org = _role == 'entreprise' || _role == 'universite';
    return EcranFormulaire(titre: _nouveau ? tr('Créer un compte') : tr('Modifier le compte'), modifie: () => _touche, envoi: _envoi, erreur: _erreur, boutons: [Bouton(_nouveau ? tr('Créer le compte') : tr('Enregistrer'), icone: 'check', action: _enregistrer)], enfants: [
      if (widget.compte?['team_of'] == null)
        ChampListe(tr('Rôle'), valeur: roles()[_role] ?? '', choix: [for (final x in roles().entries) Choix(x.key, x.value)], change: (x) => setState(() {
              _role = x.valeur;
              _touche = true;
            })),
      if (_nouveau) champ('email', tr('E-mail'), clavier: TextInputType.emailAddress, capitales: TextCapitalization.none),
      champ('first_name', tr('Prénom')),
      champ('last_name', tr('Nom')),
      if (_nouveau && _role == 'universite')
        ChampListe(tr('Nom de l’établissement'), valeur: _champs['organisation']!.text, choix: ref.watch(referenceProvider).value?.universites ?? const [], libre: true, recherche: tr('Rechercher par nom ou par sigle'), indice: tr('Rechercher'), erreur: _erreurs['organisation'], change: (x) => setState(() {
              _champs['organisation']!.text = x.valeur;
              _touche = true;
            }))
      else if (org) champ('organisation', _role == 'universite' ? tr('Nom de l’établissement') : tr('Nom de l’entreprise')),
      champ('telephone', tr('Téléphone'), facultatif: true, clavier: TextInputType.phone),
      if (org) champ('adresse', tr('Adresse'), facultatif: true, capitales: TextCapitalization.sentences),
      champ('ville', tr('Ville'), facultatif: true),
    ]);
  }
}

class _CompteCree extends ConsumerWidget {
  const _CompteCree(this.d);
  final Json d;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(langueProvider);
    return Ecran(barre: Barre(tr('Compte créé'), retour: () => Navigator.pop(context)), pied: [Bouton(tr('Terminer'), action: () => Navigator.pop(context))], enfants: [
      TitreEcran(_nom(d), texte: tr('Notez ce mot de passe provisoire maintenant : il ne sera plus affiché.')),
      Recu([(tr('E-mail'), sens(texte(d['email']))), (tr('Mot de passe provisoire'), '\u2066${texte(d['temporary_password'])}\u2069')], mono: {tr('Mot de passe provisoire')}),
      Bouton(tr('Copier ces informations'), genre: Genre.secondaire, action: () async {
        await Clipboard.setData(ClipboardData(text: '$siteUrl\n${tr('E-mail')} : ${texte(d['email'])}\n${tr('Mot de passe provisoire')} : ${texte(d['temporary_password'])}'));
        if (context.mounted) dire(context, tr('Informations copiées'));
      }),
      corpsTexte(context, tr('Transmettez-le à la personne, qui le changera dans son profil.')),
    ]);
  }
}
