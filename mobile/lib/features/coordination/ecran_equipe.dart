import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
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
import '../points/gestion/gestion.dart' show agir, corpsTexte, gestionProvider, joint, ouvrirPage, petitTexte;
import 'equipe.dart';

/// Équipe : membres et invitations du compte principal.
class EcranEquipe extends ConsumerWidget {
  const EcranEquipe({super.key});

  Future<void> _statut(BuildContext context, WidgetRef ref, Membre m) async {
    final actif = m.actif;
    if (actif && !await confirmer(context, titre: tr('Suspendre {x} ?', {'x': m.nom}), texte: tr('Son accès est coupé immédiatement. Ses tâches sont conservées.'), oui: tr('Suspendre'), danger: true)) return;
    if (context.mounted) await agir(context, ref, (api) => api.patch('$cheminEquipe${m.id}/', {'statut': actif ? 'suspendu' : 'actif'}), dit: actif ? tr('Accès suspendu') : tr('Accès réactivé'));
  }

  Future<void> _retirer(BuildContext context, WidgetRef ref, Membre m) async {
    if (!await confirmer(context, titre: tr('Retirer {x} de l’équipe ?', {'x': m.nom}), texte: tr('Son compte est supprimé. Le travail déjà fait (cotations, décisions, messages) reste en place.'), oui: tr('Retirer'), danger: true)) return;
    if (context.mounted) await agir(context, ref, (api) => api.supprimer('$cheminEquipe${m.id}/'), dit: tr('Membre retiré'));
  }

  Future<void> _annuler(BuildContext context, WidgetRef ref, Invitation i) async {
    if (!await confirmer(context, titre: tr('Annuler l’invitation ?'), texte: tr('{x} ne pourra plus utiliser le lien.', {'x': sens(i.email)}), oui: tr('Annuler l’invitation'), danger: true)) return;
    if (context.mounted) await agir(context, ref, (api) => api.supprimer('${cheminEquipe}invites/${i.id}/'), dit: tr('Invitation annulée'));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(langueProvider);
    final c = context.c;
    return EcranCharge<Object?>(
        etat: ref.watch(gestionProvider(cheminEquipe)),
        titre: tr('Équipe'),
        ecart: 12,
        retour: () => context.canPop() ? context.pop() : context.go(R.accueil),
        recharger: () => ref.refresh(gestionProvider(cheminEquipe).future),
        pied: (d) => [Bouton(tr('Inviter un membre'), icone: 'plus', action: () => ouvrirPage(context, FormulaireMembre(Equipe(objet(d)))))],
        enfants: (d) {
          final e = Equipe(objet(d));
          return [
            TitreEcran(tr('Votre équipe'), texte: tr('Chaque membre ne voit que ce que vous lui confiez.')),
            if (e.membres.isEmpty) EtatVide(icone: 'users', titre: tr('Aucun membre pour l’instant'), texte: tr('Invitez un collaborateur pour lui confier une partie du travail.')),
            for (final m in e.membres)
              Bloc(key: ValueKey('m-${m.id}'), enfants: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
                  Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                    Text(m.moi ? '${isole(m.nom)} (${tr('vous')})' : m.nom, style: Textes.subtitle.copyWith(color: c.ink)),
                    corpsTexte(context, isole(m.fonction)),
                    petitTexte(context, joint([sens(m.email), m.vuLe == null ? tr('Jamais connecté') : tr('Vu : {x}', {'x': jour(m.vuLe)})])),
                  ])),
                  Etiquette(m.actif ? tr('Actif') : tr('Suspendu'), ton: m.actif ? Ton.ok : Ton.attente),
                ]),
                _Taches(m.taches),
                if (m.modifiable) ...[
                  Bouton(tr('Modifier ses tâches'), petit: true, icone: 'pen', genre: Genre.secondaire, action: () => ouvrirPage(context, FormulaireMembre(e, membre: m))),
                  Row(spacing: 8, children: [
                    Expanded(child: Bouton(m.actif ? tr('Suspendre') : tr('Réactiver'), petit: true, genre: Genre.discret, action: () => _statut(context, ref, m))),
                    Expanded(child: Bouton(tr('Retirer'), petit: true, genre: Genre.discret, action: () => _retirer(context, ref, m))),
                  ]),
                ] else if (!m.moi)
                  petitTexte(context, tr('Ses tâches sont plus larges que les vôtres : vous ne pouvez pas le modifier.')),
              ]),
            if (e.invitations.isNotEmpty) TitrePartie(tr('Invitations en attente')),
            for (final i in e.invitations)
              Bloc(key: ValueKey('i-${i.id}'), enfants: [
                Text(i.nom, style: Textes.subtitle.copyWith(color: c.ink)),
                corpsTexte(context, joint([isole(i.fonction), sens(i.email)])),
                if (i.invitePar.isNotEmpty) petitTexte(context, tr('Invité(e) par {x}, le {d}', {'x': isole(i.invitePar), 'd': jour(i.creeeLe)})),
                i.expiree ? Etiquette(tr('Expirée'), ton: Ton.erreur) : petitTexte(context, tr('Lien valable jusqu’au {x}', {'x': jour(i.finLe)})),
                _Taches(i.taches),
                if (i.expiree)
                  Bouton(tr('Renouveler le lien'), petit: true, genre: Genre.secondaire, action: () => agir(context, ref, (api) => api.patch('${cheminEquipe}invites/${i.id}/', const {}), dit: tr('Nouveau lien prêt, valable 7 jours.')))
                else
                  Bouton(tr('Partager le lien'), petit: true, icone: 'share', genre: Genre.secondaire, action: () => _partager(context, i)),
                Bouton(tr('Annuler l’invitation'), petit: true, genre: Genre.discret, action: () => _annuler(context, ref, i)),
              ]),
          ];
        });
  }
}

/// Le message partagé reste en français : il sort de l'application.
Future<void> _partager(BuildContext context, Invitation i) async {
  try {
    await SharePlus.instance.share(ShareParams(text: 'Bonjour ${i.prenom}, voici votre invitation à rejoindre l’équipe STEP-Up comme « ${i.fonction} ». Ce lien est personnel et ne sert qu’une fois :\n${i.lien}', subject: 'Invitation STEP-Up'));
  } catch (_) {
    if (context.mounted) dire(context, tr('Le partage n’a pas abouti.'));
  }
}

/// « 5 tâches », à déplier.
class _Taches extends StatefulWidget {
  const _Taches(this.taches);
  final List<String> taches;
  @override
  State<_Taches> createState() => _TachesState();
}

class _TachesState extends State<_Taches> {
  bool _ouvert = false;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 4, children: [
        Rangee(icone: _ouvert ? 'minus' : 'plus', titre: tr('Tâches : {n}', {'n': widget.taches.length}), action: () => setState(() => _ouvert = !_ouvert)),
        if (_ouvert) for (final t in widget.taches) Padding(padding: const EdgeInsetsDirectional.only(start: 12), child: corpsTexte(context, '• ${nomTache(t)}')),
      ]);
}

/// Inviter un membre, ou modifier les tâches d'un membre.
class FormulaireMembre extends ConsumerStatefulWidget {
  const FormulaireMembre(this.equipe, {super.key, this.membre});
  final Equipe equipe;
  final Membre? membre;
  @override
  ConsumerState<FormulaireMembre> createState() => _FormulaireMembreState();
}

class _FormulaireMembreState extends ConsumerState<FormulaireMembre> {
  late final _prenom = TextEditingController(), _nom = TextEditingController(), _email = TextEditingController();
  late final _titre = TextEditingController(text: widget.membre?.fonction ?? '');
  late final Set<String> _taches = {...?widget.membre?.taches};
  late final _avant = {..._taches};
  Fonction? _modele;
  Map<String, String> _erreurs = const {};
  String? _erreur;
  bool _envoi = false;

  @override
  void dispose() {
    for (final t in [_prenom, _nom, _email, _titre]) {
      t.dispose();
    }
    super.dispose();
  }

  bool get _modifie => _titre.text != (widget.membre?.fonction ?? '') || [_prenom, _nom, _email].any((t) => t.text.isNotEmpty) || _taches.length != _avant.length || !_taches.containsAll(_avant);

  /// Intitulé enregistré quand la case est vide, comme sur le site.
  String get _fonction {
    final m = _modele, saisi = _titre.text.trim();
    if (saisi.isNotEmpty) return saisi;
    if (m == null) return 'Fonction personnalisée';
    return m.taches.length == _taches.length && _taches.containsAll(m.taches) ? m.nom : '${m.nom} (personnalisée)';
  }

  Future<void> _enregistrer() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final m = widget.membre, email = _email.text.trim().toLowerCase();
    final fautes = {
      if (m == null && _prenom.text.trim().isEmpty) 'first_name': tr('À compléter.'),
      if (m == null && _nom.text.trim().isEmpty) 'last_name': tr('À compléter.'),
      if (m == null && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) 'email': tr('Adresse e-mail invalide.'),
    };
    if (fautes.isNotEmpty || _taches.isEmpty) {
      return setState(() {
        _erreurs = fautes;
        _erreur = fautes.isNotEmpty ? tr('Corrigez les champs signalés.') : tr('Cochez au moins une tâche.');
      });
    }
    setState(() {
      _erreurs = const {};
      _erreur = null;
      _envoi = true;
    });
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider), taches = [for (final t in widget.equipe.catalogue) if (_taches.contains(t)) t], fonction = _fonction;
    Object? r;
    try {
      if (m == null) {
        r = await api.post(cheminEquipe, {'email': email, 'first_name': _prenom.text.trim(), 'last_name': _nom.text.trim(), 'fonction': fonction, 'preset': _modele?.id ?? '', 'tasks': taches});
      } else {
        await api.patch('$cheminEquipe${m.id}/', {'fonction': fonction, 'tasks': taches});
      }
    } on ErreurApi catch (e) {
      k.invalidate(gestionProvider);
      if (!mounted) return;
      return setState(() {
        _envoi = false;
        _erreurs = {for (final x in e.champs.entries) x.key: tr(x.value)};
        _erreur = messageEnvoi(e);
      });
    }
    k.invalidate(gestionProvider);
    if (!mounted) return;
    if (m != null) {
      dire(context, tr('Tâches mises à jour'));
      return Navigator.of(context).pop();
    }
    final i = Invitation(objet(r));
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => _Invite(i, envoyee: objet(r)['mailed'] == true)));
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final e = widget.equipe, m = widget.membre, miennes = e.miennes, c = context.c;
    final modeles = [for (final f in fonctions(ref.watch(moiProvider)?.role ?? '', e.catalogue)) if (f.taches.isNotEmpty && miennes.containsAll(f.taches)) f];
    return EcranFormulaire(
        titre: m == null ? tr('Inviter un membre') : tr('Tâches de {x}', {'x': m.nom}),
        modifie: () => _modifie,
        envoi: _envoi,
        erreur: _erreur,
        boutons: [Bouton(m == null ? tr('Créer l’invitation') : tr('Enregistrer'), icone: 'check', action: _enregistrer)],
        enfants: [
          if (m == null) ...[
            Champ(tr('Prénom'), controle: _prenom, erreur: _erreurs['first_name'], capitales: TextCapitalization.words),
            Champ(tr('Nom'), controle: _nom, erreur: _erreurs['last_name'], capitales: TextCapitalization.words),
            Champ(tr('E-mail professionnel'), controle: _email, erreur: _erreurs['email'], clavier: TextInputType.emailAddress),
          ],
          ChampListe(tr('Fonction'),
              valeur: _modele == null ? tr('Personnalisée') : tr(_modele!.nom),
              choix: [Choix('', tr('Personnalisée'), detail: tr('Je coche moi-même')), for (final f in modeles) Choix(f.id, tr(f.nom), detail: tr('Tâches : {n}', {'n': f.taches.length}))],
              change: (x) => setState(() {
                    _modele = modeles.where((f) => f.id == x.valeur).firstOrNull;
                    if (_modele == null) return;
                    _titre.clear();
                    _taches
                      ..clear()
                      ..addAll(_modele!.taches);
                  })),
          Champ(tr('Intitulé affiché'), controle: _titre, facultatif: true, max: 120, indice: tr('Ex. : Chargée des admissions'), change: (_) => setState(() {})),
          TitrePartie(tr('Tâches : {n}', {'n': _taches.length})),
          corpsTexte(context, tr('Toujours accessibles à tous les membres : Accueil, Actualités et e-Valve (lecture), Messages, Profil.')),
          for (final (nom, l) in domaines())
            if (l.any((t) => miennes.contains(t.$1) && e.catalogue.contains(t.$1)))
              Bloc(key: ValueKey(nom), ecart: 4, enfants: [
                Row(children: [
                  Expanded(child: Text(nom, style: Textes.subtitle.copyWith(color: c.ink))),
                  if ([for (final (id, _, _) in l) if (miennes.contains(id) && e.catalogue.contains(id)) id] case final ids when ids.length > 1)
                    Lien(_taches.containsAll(ids) ? tr('Tout décocher') : tr('Tout cocher'), action: () => setState(() => _taches.containsAll(ids) ? _taches.removeAll(ids) : _taches.addAll(ids))),
                ]),
                for (final (id, libelle, sensible) in l)
                  if (miennes.contains(id) && e.catalogue.contains(id))
                    Coche(sensible ? '$libelle (${tr('sensible')})' : libelle, valeur: _taches.contains(id), change: (v) => setState(() => v ? _taches.add(id) : _taches.remove(id))),
              ]),
        ]);
  }
}

/// Invitation créée : le lien à transmettre.
class _Invite extends ConsumerWidget {
  const _Invite(this.i, {required this.envoyee});
  final Invitation i;
  final bool envoyee;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(langueProvider);
    return Ecran(
        barre: Barre(tr('Invitation'), retour: () => Navigator.of(context).pop()),
        pied: [Bouton(tr('Partager le lien'), icone: 'share', action: () => _partager(context, i)), Bouton(tr('Terminer'), genre: Genre.discret, action: () => Navigator.of(context).pop())],
        enfants: [
          TitreEcran(tr('Invitation créée'), texte: envoyee ? tr('{x} reçoit un e-mail avec un lien valable 7 jours. Vous pouvez aussi le transmettre vous-même.', {'x': isole(i.nom)}) : tr('Transmettez ce lien à {x} : il est valable 7 jours et ne sert qu’une fois.', {'x': isole(i.nom)})),
          Bloc(enfants: [SelectableText(i.lien, textDirection: TextDirection.ltr, style: context.corps.copyWith(color: context.c.ink))]),
          corpsTexte(context, tr('La personne choisit son mot de passe, puis se connecte avec {x}.', {'x': sens(i.email)})),
        ]);
  }
}
