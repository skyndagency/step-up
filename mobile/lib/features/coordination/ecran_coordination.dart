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
import '../../design/theme.dart';
import '../actualites/ecran_rediger.dart' show redige;
import '../messages/ecran_messages.dart';
import '../messages/messages.dart';
import '../notifications/notifications.dart';
import '../parcours/fenetre_compte.dart';
import '../scanner/ecran_scanner.dart';
import 'candidatures.dart';
import 'coordination.dart';
import 'ecran_activation.dart';
import 'ecran_dossier.dart';
import 'ecran_examen.dart';
import 'ecran_inscription.dart';
import 'ecran_jury.dart';
import 'jury.dart';

/// Espace Coordination : À traiter, Cohortes, Scanner, Messages, Plus.
class EcranCoordination extends ConsumerStatefulWidget {
  const EcranCoordination({super.key});
  @override
  ConsumerState<EcranCoordination> createState() => _EcranCoordinationState();
}

class _EcranCoordinationState extends ConsumerState<EcranCoordination> {
  String _onglet = 'traiter';
  final _vus = {'traiter'};
  void _aller(String i) => setState(() => _vus.add(_onglet = i));

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider);
    if (u == null) return const Scaffold();
    final jury = voitJury(u);
    final aTraiter = (u.peut('coord.insc.view') ? ref.watch(inscriptionsProvider(enAttente)).value?.attente ?? 0 : 0) + (u.peut('coord.act.view') ? ref.watch(activationsProvider).value?.ouvertes.length ?? 0 : 0) +
        (u.peut('coord.cand.view') ? ref.watch(candidaturesProvider).value?.aExaminer ?? 0 : 0) +
        (jury ? ref.watch(juryProvider(null)).value?.aTraiter ?? 0 : 0);
    // Un onglet se construit à sa première ouverture, puis garde sa position et sa recherche.
    final onglets = <(String, Widget, Destination)>[
      ('traiter', const _ATraiter(), (icone: 'inbox', libelle: tr('À traiter'), nombre: aTraiter)),
      if (jury) ('jury', const EcranJury(onglet: true), (icone: 'id', libelle: tr('Cohortes'), nombre: 0)),
      if (u.peut('coord.pay.scan')) ('scanner', const EcranScanner(onglet: true), (icone: 'scan', libelle: tr('Scanner'), nombre: 0)),
      ('messages', const EcranMessages(onglet: true), (icone: 'mail', libelle: tr('Messages'), nombre: ref.watch(messagesProvider).value?.nonLus ?? 0)),
      ('plus', const _Plus(), (icone: 'menu', libelle: tr('Plus'), nombre: 0)),
    ];
    // Une tâche retirée fait disparaître son onglet : on revient alors au premier.
    final rang = onglets.indexWhere((o) => o.$1 == _onglet), actif = rang < 0 ? 0 : rang;
    return PopScope(
        canPop: actif == 0,
        onPopInvokedWithResult: (sorti, _) {
          if (!sorti) _aller('traiter');
        },
        child: Scaffold(
            body: IndexedStack(index: actif, sizing: StackFit.expand, children: [for (final (cle, e, _) in onglets) KeyedSubtree(key: ValueKey(cle), child: _vus.contains(cle) ? e : const SizedBox())]),
            bottomNavigationBar: BarreNavigation(destinations: [for (final o in onglets) o.$3], active: actif, change: (i) => _aller(onglets[i].$1))));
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
  DateTime _lu = DateTime.now();

  @override
  void initState() {
    super.initState();
    // Les dossiers et les CV pèsent : un aller-retour rapide vers une autre application ne relit pas tout.
    _vie = AppLifecycleListener(onResume: () {
      if (DateTime.now().difference(_lu) > const Duration(minutes: 1)) _actualiser().ignore();
    });
  }

  @override
  void dispose() {
    _vie.dispose();
    super.dispose();
  }

  /// Le compte est relu aussi : les tâches d'un membre d'équipe peuvent changer.
  Future<void> _actualiser() => _enCours ??= () async {
        _lu = DateTime.now();
        ref.invalidate(notificationsProvider);
        ref.invalidate(messagesProvider);
        final u = ref.read(moiProvider);
        await Future.wait<void>([
          ref.read(sessionProvider.notifier).actualiser(),
          if (u != null && u.peut('coord.insc.view')) ref.refresh(inscriptionsProvider(enAttente).future),
          if (u != null && u.peut('coord.act.view')) ref.refresh(activationsProvider.future),
          if (u != null && u.peut('coord.cand.view')) ref.refresh(candidaturesProvider.future),
          if (u != null && voitJury(u)) ref.refresh(juryProvider(null).future),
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
    final c = context.c, insc = u.peut('coord.insc.view'), act = u.peut('coord.act.view'), cand = u.peut('coord.cand.view'), coh = voitJury(u);
    final i = insc ? ref.watch(inscriptionsProvider(enAttente)) : null, a = act ? ref.watch(activationsProvider) : null, k = cand ? ref.watch(candidaturesProvider) : null, d = coh ? ref.watch(juryProvider(null)) : null;
    final sources = <AsyncValue<Object?>>[?i, ?a, ?k, ?d];
    final attente = sources.any((x) => !x.hasValue && !(x.hasError && !x.isLoading)), panne = sources.where((x) => !x.hasValue && x.hasError && !x.isLoading).firstOrNull;
    final taches = file(i?.value?.liste_ ?? const [], a?.value?.ouvertes ?? const [], dossiers: d?.value?.dossiers ?? const [], recrutement: k?.value);
    final chiffres = [
      if (insc) Chiffre(i?.value == null ? '–' : '${i!.value!.attente}', tr('Inscriptions en attente'), action: () => context.push(R.inscriptions)),
      if (act) Chiffre(a?.value == null ? '–' : '${a!.value!.ouvertes.length}', tr('Demandes d’activation'), action: () => context.push(R.activations)),
      if (coh) Chiffre(d?.value == null ? '–' : '${d!.value!.aTraiter}', tr('Dossiers Cohorte à traiter'), action: () => context.push(R.jury)),
      if (cand) Chiffre(k?.value == null ? '–' : '${k!.value!.aExaminer}', tr('Candidatures à examiner'), action: () => context.push(R.candidatures)),
    ];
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
          if (chiffres.isNotEmpty)
            Column(spacing: 8, children: [
              for (var n = 0; n < chiffres.length; n += 2)
                IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [for (final x in chiffres.skip(n).take(2)) Expanded(child: x)])),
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
            sources.isEmpty
                ? EtatVide(icone: 'shield', titre: tr('Aucune tâche à traiter ici'), texte: tr('Le responsable de votre équipe ne vous a confié aucune demande à traiter.'))
                : EtatVide(icone: 'check', ton: Ton.ok, titre: tr('Tout est traité'), texte: tr('Aucune demande en attente.')),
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
    void ouvrir() => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => switch (t.source) { final Inscrit u => EcranInscription(u), final Demande d => EcranActivation(d.genre, d.cle), final DossierJury d => EcranDossier(null, d.id), final CandidatureRecue a => EcranExamen(a.id), _ => const SizedBox() }));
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
    return Ecran(barre: Barre(tr('Plus')), ecart: 8, enfants: [
      TitrePartie(tr('Coordination')),
      if (u.peut('coord.cand.view') || u.role == 'superadmin') Rangee(icone: 'pulse', titre: tr('Pilotage'), detail: tr('Candidatures reçues, transmises, retenues'), action: () => context.push(R.pilotage)),
      if (u.peut('coord.insc.view')) Rangee(icone: 'user', titre: tr('Inscriptions étudiantes'), detail: tr('Valider, refuser, retrouver un matricule'), action: () => context.push(R.inscriptions)),
      if (u.peut('coord.act.view')) Rangee(icone: 'key', titre: tr('Demandes d’activation'), detail: tr('Universités, stages et CP signalés'), action: () => context.push(R.activations)),
      if (u.peut('coord.cand.view')) Rangee(icone: 'bag', titre: tr('Candidatures aux offres'), detail: tr('Examiner, transmettre à l’entreprise'), action: () => context.push(R.candidatures)),
      if (u.peut('coord.pay.view')) Rangee(icone: 'ticket', titre: tr('Activités et formations'), detail: tr('Créer, suivre les inscrits, confirmer les virements'), action: () => context.push(R.activitesGestion)),
      if (u.peut('coord.elec.view')) Rangee(icone: 'vote', titre: tr('Élections'), detail: tr('Candidatures, codes, participation, résultats'), action: () => context.push(R.electionsGestion)),
      if (u.peut('coord.sond.view')) Rangee(icone: 'chart', titre: tr('Sondages'), detail: tr('Questions, publication, résultats'), action: () => context.push(R.sondagesGestion)),
      if (u.peut('coord.aud.view')) Rangee(icone: 'users', titre: tr('Auditoires'), detail: tr('Chefs de promotion, demandes, fin d’année'), action: () => context.push(R.auditoiresGestion)),
      if (u.peut('coord.points.view') || u.peut('coord.points.scan')) Rangee(icone: 'star', titre: tr('Points des étudiants'), detail: tr('Conseil, missions, événements, échanges, budgets'), action: () => context.push(R.pointsGestion)),
      if (u.peut('coord.agenda.view') && u.role == 'coordination') Rangee(icone: 'clock', titre: tr('Rendez-vous'), detail: tr('Entretiens fixés par les entreprises'), action: () => context.push(R.agendaCoord)),
      if (u.peut('coord.agenda.manage')) Rangee(icone: 'user', titre: tr('Rendez-vous des étudiants'), detail: tr('Accorder, accueillir, direction et horaires'), action: () => context.push(R.audienceCoord)),
      if (u.peut('coord.mod.view')) Rangee(icone: 'shield', titre: tr('Signalements'), detail: tr('Messages et commentaires signalés'), action: () => context.push(R.signalements)),
      if (u.peut('team.manage')) Rangee(icone: 'users', titre: tr('Équipe'), detail: tr('Inviter un collaborateur, choisir ses tâches'), action: () => context.push(R.equipe)),
      if (u.role == 'superadmin') Rangee(icone: 'share', titre: tr('Campagnes d’inscription'), detail: tr('QR code à présenter, suivi en direct'), action: () => context.push(R.campagnes)),
      if (u.role == 'superadmin') ...[
        if (u.peut('admin.users.view')) Rangee(icone: 'users', titre: tr('Utilisateurs'), detail: tr('Retrouver, valider, suspendre, créer un compte'), action: () => context.push(R.utilisateurs)),
        if (u.peut('admin.sec.view')) Rangee(icone: 'lock', titre: tr('Sécurité'), detail: tr('Personnes en ligne, connexions refusées'), action: () => context.push(R.securite)),
        if (u.peut('admin.journal.view')) Rangee(icone: 'book', titre: tr('Journal'), detail: tr('Qui a fait quoi, et quand'), action: () => context.push(R.journal)),
      ],
      // Membre d'équipe désigné à l'accueil d'une activité sans avoir l'onglet Scanner.
      if (!u.peut('coord.pay.scan')) const RangeeScanner(),
      const SizedBox(height: 8),
      TitrePartie(tr('Informations')),
      Rangee(icone: 'news', titre: tr('Actualités'), detail: redige(u) ? tr('Écrire, publier, suivre les réactions') : tr('Annonces, opportunités, sondages'), action: () => context.push(R.actualites)),
      Rangee(icone: 'board', titre: tr('e-Valve'), detail: u.peut('coord.valve.publish') ? tr('Publier et retirer les avis officiels') : tr('Avis officiels'), action: () => context.push(R.valve)),
      const SizedBox(height: 8),
      TitrePartie(tr('Mon compte')),
      Rangee(icone: 'user', titre: isole('${u.prenom} ${u.nom}'.trim()), detail: u.fonction.isEmpty ? (u.role == 'superadmin' ? tr('Administrateur') : tr('Coordination')) : u.fonction, action: () => ouvrirCompte(context)),
    ]);
  }
}
