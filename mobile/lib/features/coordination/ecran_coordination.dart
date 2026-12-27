import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/navigation.dart';
import '../../design/site.dart';
import '../../design/theme.dart';
import '../messages/ecran_messages.dart';
import '../messages/messages.dart';
import '../notifications/notifications.dart';
import '../parcours/fenetre_compte.dart';
import 'coordination.dart';
import 'ecran_activation.dart';
import 'ecran_inscription.dart';

/// Espace Coordination : À traiter, Messages, Plus.
class EcranCoordination extends ConsumerStatefulWidget {
  const EcranCoordination({super.key});
  @override
  ConsumerState<EcranCoordination> createState() => _EcranCoordinationState();
}

class _EcranCoordinationState extends ConsumerState<EcranCoordination> {
  int _onglet = 0;
  final _vus = {0};
  void _aller(int i) => setState(() => _vus.add(_onglet = i));

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider);
    if (u == null) return const Scaffold();
    final aTraiter = (u.peut('coord.insc.view') ? ref.watch(inscriptionsProvider(enAttente)).value?.attente ?? 0 : 0) + (u.peut('coord.act.view') ? ref.watch(activationsProvider).value?.ouvertes.length ?? 0 : 0);
    // Un onglet se construit à sa première ouverture, puis garde sa position et sa recherche.
    const ecrans = [_ATraiter(), EcranMessages(onglet: true), _Plus()];
    return PopScope(
        canPop: _onglet == 0,
        onPopInvokedWithResult: (sorti, _) {
          if (!sorti) _aller(0);
        },
        child: Scaffold(
            body: IndexedStack(index: _onglet, sizing: StackFit.expand, children: [for (final (i, e) in ecrans.indexed) _vus.contains(i) ? e : const SizedBox()]),
            bottomNavigationBar: BarreNavigation(
                destinations: [
                  (icone: 'inbox', libelle: tr('À traiter'), nombre: aTraiter),
                  (icone: 'mail', libelle: tr('Messages'), nombre: ref.watch(messagesProvider).value?.nonLus ?? 0),
                  (icone: 'menu', libelle: tr('Plus'), nombre: 0),
                ],
                active: _onglet,
                change: _aller)));
  }
}

/// File des demandes à traiter, de la plus urgente à la moins urgente.
class _ATraiter extends ConsumerStatefulWidget {
  const _ATraiter();
  @override
  ConsumerState<_ATraiter> createState() => _ATraiterState();
}

class _ATraiterState extends ConsumerState<_ATraiter> {
  static const _pas = 15;
  late final AppLifecycleListener _vie;
  Future<void>? _enCours;
  int _montrees = _pas;

  @override
  void initState() {
    super.initState();
    _vie = AppLifecycleListener(onResume: () => _actualiser().ignore());
  }

  @override
  void dispose() {
    _vie.dispose();
    super.dispose();
  }

  /// Le compte est relu aussi : les tâches d'un membre d'équipe peuvent changer.
  Future<void> _actualiser() => _enCours ??= () async {
        ref.invalidate(notificationsProvider);
        ref.invalidate(messagesProvider);
        final u = ref.read(moiProvider);
        await Future.wait<void>([
          ref.read(sessionProvider.notifier).actualiser(),
          if (u != null && u.peut('coord.insc.view')) ref.refresh(inscriptionsProvider(enAttente).future),
          if (u != null && u.peut('coord.act.view')) ref.refresh(activationsProvider.future),
        ]);
      }()
          .whenComplete(() => _enCours = null);

  Future<void> _tirer() async {
    try {
      await _actualiser();
    } catch (e) {
      if (mounted) dire(context, messageErreur(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider);
    if (u == null) return const SizedBox();
    final c = context.c, insc = u.peut('coord.insc.view'), act = u.peut('coord.act.view');
    final i = insc ? ref.watch(inscriptionsProvider(enAttente)) : null, a = act ? ref.watch(activationsProvider) : null;
    final attente = [?i, ?a].any((x) => !x.hasValue && !(x.hasError && !x.isLoading)), panne = [?i, ?a].where((x) => !x.hasValue && x.hasError && !x.isLoading).firstOrNull;
    final taches = file(i?.value?.liste_ ?? const [], a?.value?.ouvertes ?? const []);
    final urgentes = taches.where((t) => t.urgence == Urgence.haute).length;
    return Ecran(
        barre: Barre(null, fin: Row(mainAxisSize: MainAxisSize.min, children: [
          BoutonIcone('bell', libelle: tr('Notifications'), nombre: ref.watch(nonLuesProvider), action: () => context.push(R.notifications)),
          BoutonIcone('user', libelle: tr('Mon compte'), action: () => ouvrirCompte(context)),
        ])),
        rafraichir: _tirer,
        ecart: 16,
        enfants: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
            Semantics(header: true, child: Text(tr('Bonjour {x}.', {'x': u.prenom}), style: Textes.display.copyWith(color: c.ink))),
            Text(jourComplet(DateTime.now()), style: Textes.caption.copyWith(color: c.ink3)),
          ]),
          if (insc || act)
            Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
              if (insc) Expanded(child: Chiffre(i?.value == null ? '–' : '${i!.value!.attente}', tr('Inscriptions en attente'), action: () => context.push(R.inscriptions))),
              if (act) Expanded(child: Chiffre(a?.value == null ? '–' : '${a!.value!.ouvertes.length}', tr('Demandes d’activation'), action: () => context.push(R.activations))),
            ]),
          TitrePartie(tr('À traiter')),
          if (panne != null) ...[Alerte(messageErreur(panne.error), ton: Ton.erreur), Bouton(tr('Réessayer'), genre: Genre.secondaire, petit: true, action: _tirer)],
          if (urgentes > 0) Alerte(tr('En attente depuis plus de 48 heures : {n}', {'n': urgentes}), ton: Ton.attente),
          if (taches.isNotEmpty)
            Bloc(marge: EdgeInsets.zero, ecart: 0, enfants: [
              for (final (n, t) in taches.take(_montrees).indexed) ...[if (n > 0) Divider(height: 1, thickness: 1, color: c.line), LigneTache(t)],
            ])
          else if (attente)
            const Squelette(hauteur: 200)
          else if (panne == null)
            !insc && !act
                ? EtatVide(icone: 'shield', titre: tr('Aucune tâche à traiter ici'), texte: tr('Le responsable de votre équipe ne vous a pas confié les inscriptions ni les demandes d’activation.'))
                : EtatVide(icone: 'check', ton: Ton.ok, titre: tr('Tout est traité'), texte: tr('Aucune inscription ni demande d’activation en attente.')),
          if (taches.length > _montrees) Bouton(tr('Afficher la suite'), genre: Genre.secondaire, action: () => setState(() => _montrees += _pas)),
        ]);
  }
}

/// Rangée de la file : point d'urgence, initiales, nom, nature et âge.
class LigneTache extends StatelessWidget {
  const LigneTache(this.t, {super.key});
  final Tache t;
  @override
  Widget build(BuildContext context) {
    final c = context.c, tard = t.urgence == Urgence.haute;
    void ouvrir() => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => switch (t.source) { final Inscrit u => EcranInscription(u), final Demande d => EcranActivation(d.genre, d.cle), _ => const SizedBox() }));
    return Semantics(
        button: true,
        label: [if (tard) tr('Urgent'), t.titre, t.detail, age(t.depuis)].join(', '),
        excludeSemantics: true,
        onTap: ouvrir,
        child: InkWell(
            onTap: ouvrir,
            child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: switch (t.urgence) { Urgence.haute => c.err, Urgence.jour => c.brandYellow, Urgence.basse => c.ink4 })),
                  const SizedBox(width: 10),
                  Container(width: 36, height: 36, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: c.wash), child: switch (t.source) { final Demande d => Icone(d.icone, taille: 18, couleur: c.action), _ => Text(initiales(t.titre), textScaler: TextScaler.noScaling, style: Textes.caption.copyWith(color: c.action)) }),
                  const SizedBox(width: 10),
                  Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t.titre, maxLines: 2, overflow: TextOverflow.ellipsis, style: Textes.bodyStrong.copyWith(color: c.ink)),
                    Text(t.detail, maxLines: 2, overflow: TextOverflow.ellipsis, style: Textes.caption.copyWith(color: c.ink3)),
                  ])),
                  const SizedBox(width: 8),
                  Text(age(t.depuis), style: Textes.caption.copyWith(color: tard ? c.err : c.ink3)),
                ]))));
  }
}

/// Nombre et son libellé ; cliquable si [action] est donné.
class Chiffre extends StatelessWidget {
  const Chiffre(this.valeur, this.libelle, {super.key, this.action});
  final String valeur, libelle;
  final VoidCallback? action;
  @override
  Widget build(BuildContext context) => Semantics(
      button: action != null,
      label: '$libelle : $valeur',
      excludeSemantics: true,
      onTap: action,
      child: Material(
          color: context.c.surface,
          shape: RoundedRectangleBorder(borderRadius: rayon, side: BorderSide(color: context.c.line)),
          child: InkWell(
              borderRadius: rayon,
              onTap: action,
              child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                    Text(valeur, style: Textes.titleLg.copyWith(color: context.c.ink)),
                    Text(libelle, style: Textes.caption.copyWith(color: context.c.ink2)),
                  ])))));
}

class _Plus extends ConsumerWidget {
  const _Plus();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider);
    if (u == null) return const SizedBox();
    // Pages de la Coordination qui restent sur le site : (tâche, icône, titre, lien).
    final site = [
      ('coord.coh.view', 'id', tr('Jury de la Cohorte'), '#/coord/cohorte'),
      ('coord.cand.view', 'inbox', tr('Candidatures aux offres'), '#/coord/candidatures'),
      ('coord.pay.view', 'ticket', tr('Activités et paiements'), '#/coord/activites'),
      ('coord.elec.view', 'vote', tr('Élections'), '#/coord/elections'),
      ('coord.aud.view', 'users', tr('Auditoires'), '#/coord/auditoires'),
      ('coord.points.view', 'pulse', tr('Points des étudiants'), '#/coord/points'),
    ].where((x) => u.peut(x.$1)).toList();
    return Ecran(barre: Barre(tr('Plus')), ecart: 8, enfants: [
      TitrePartie(tr('Coordination')),
      if (u.peut('coord.cand.view') || u.role == 'superadmin') Rangee(icone: 'pulse', titre: tr('Pilotage'), detail: tr('Candidatures reçues, transmises, retenues'), action: () => context.push(R.pilotage)),
      if (u.peut('coord.insc.view')) Rangee(icone: 'user', titre: tr('Inscriptions étudiantes'), detail: tr('Valider, refuser, retrouver un matricule'), action: () => context.push(R.inscriptions)),
      if (u.peut('coord.act.view')) Rangee(icone: 'key', titre: tr('Demandes d’activation'), detail: tr('Universités, stages et CP signalés'), action: () => context.push(R.activations)),
      const SizedBox(height: 8),
      TitrePartie(tr('Informations')),
      Rangee(icone: 'news', titre: tr('Actualités'), detail: tr('Annonces, opportunités, sondages'), action: () => context.push(R.actualites)),
      Rangee(icone: 'board', titre: tr('e-Valve'), detail: tr('Avis officiels'), action: () => context.push(R.valve)),
      if (site.isNotEmpty) ...[
        const SizedBox(height: 8),
        TitrePartie(tr('Sur le site pour l’instant')),
        for (final (_, icone, titre, lien) in site) Rangee(icone: icone, titre: titre, action: () => ouvrirSurSite(context, lien)),
      ],
      const SizedBox(height: 8),
      TitrePartie(tr('Mon compte')),
      Rangee(icone: 'user', titre: isole('${u.prenom} ${u.nom}'.trim()), detail: u.fonction.isEmpty ? (u.role == 'superadmin' ? tr('Administrateur') : tr('Coordination')) : u.fonction, action: () => ouvrirCompte(context)),
    ]);
  }
}
