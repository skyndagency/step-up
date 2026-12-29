import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart' show Json;
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/modeles.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/fichier_serveur.dart' show Jauge;
import '../../design/jetons.dart';
import '../../design/navigation.dart';
import '../../design/theme.dart';
import '../agenda/carte_rdv.dart';
import '../agenda/rendez_vous.dart';
import '../agenda/vue_mois.dart';
import '../coordination/ecran_coordination.dart' show Chiffre;
import '../coordination/candidatures.dart' show CandidatureRecue;
import '../coordination/coordination.dart' show Recrutement;
import '../coordination/ecran_pilotage.dart' show Colonnes;
import '../coordination/motif.dart';
import '../emplois/emplois.dart' show Emplois, emploisProvider;
import '../messages/ecran_messages.dart';
import '../messages/messages.dart';
import '../notifications/notifications.dart';
import '../parcours/fenetre_compte.dart';
import '../points/gestion/gestion.dart' show ouvrirPage;
import '../stage/stage.dart';
import 'ecran_candidatures_recues.dart';
import 'ecran_codes.dart';
import 'ecran_cotations.dart';
import 'ecran_fils.dart';
import 'ecran_stagiaires.dart';
import 'organisation.dart';

const _voirCodes = ['uni.dem.view', 'uni.etu.view', 'uni.codes.generate', 'uni.codes.revoke', 'uni.codes.letters'], _voirCotations = ['uni.cot.view', 'uni.suivi.view'];
const _voirStagiaires = ['ent.stag.view', 'ent.aca.decide', 'ent.aca.dispo'], _voirEmplois = ['ent.offres.view', 'ent.cand.view', 'ent.agenda.view'];

/// Espace d'une entreprise ou d'un établissement : Accueil, ses deux files de travail, Messages, Plus.
class EcranPro extends ConsumerStatefulWidget {
  const EcranPro({super.key});
  @override
  ConsumerState<EcranPro> createState() => _EcranProState();
}

class _EcranProState extends ConsumerState<EcranPro> {
  String _onglet = 'accueil';
  final _vus = {'accueil'};
  void _aller(String i) => setState(() => _vus.add(_onglet = i));

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider);
    if (u == null) return const Scaffold();
    final e = ref.watch(stageProvider).value, ecole = u.role == 'universite';
    final nouvelles = !ecole && u.peut('ent.cand.view') ? recues(ref.watch(emploisProvider).value ?? Emplois(const {})).where((a) => !a.retiree && a.suivi == 'nouvelle').length : 0;
    final onglets = <(String, Widget, Destination)>[
      ('accueil', _Accueil(_aller), (icone: 'home', libelle: tr('Accueil'), nombre: 0)),
      if (ecole && peutUne(u, _voirCodes)) ('codes', const EcranCodes(onglet: true), (icone: 'key', libelle: tr('Codes'), nombre: nombre(e?.j['pending_requests']))),
      if (ecole && peutUne(u, _voirCotations)) ('cotations', const EcranCotations(onglet: true), (icone: 'book', libelle: tr('Cotations'), nombre: nombre(e?.j['counts']))),
      if (!ecole && u.peut('ent.cand.view')) ('candidatures', const EcranCandidaturesRecues(onglet: true), (icone: 'inbox', libelle: tr('Candidats'), nombre: nouvelles)),
      if (!ecole && peutUne(u, _voirStagiaires)) ('stagiaires', const EcranStagiaires(onglet: true), (icone: 'users', libelle: tr('Stagiaires'), nombre: aAccueillir(e))),
      ('messages', const EcranMessages(onglet: true), (icone: 'mail', libelle: tr('Messages'), nombre: ref.watch(messagesProvider).value?.nonLus ?? 0)),
      ('plus', const _Plus(), (icone: 'menu', libelle: tr('Plus'), nombre: filsNonLus(e))),
    ];
    final rang = onglets.indexWhere((o) => o.$1 == _onglet), actif = rang < 0 ? 0 : rang;
    return PopScope(
        canPop: actif == 0,
        onPopInvokedWithResult: (sorti, _) {
          if (!sorti) _aller('accueil');
        },
        child: Scaffold(
            body: IndexedStack(index: actif, sizing: StackFit.expand, children: [for (final (cle, w, _) in onglets) KeyedSubtree(key: ValueKey(cle), child: _vus.contains(cle) ? w : const SizedBox())]),
            bottomNavigationBar: BarreNavigation(destinations: [for (final o in onglets) o.$3], active: actif, change: (i) => _aller(onglets[i].$1))));
  }
}

/// Étudiants autorisés qui attendent la réponse de l'entreprise.
int aAccueillir(EtatStage? e) => (e?.codes ?? const <CodeStage>[]).where((k) => k.actif && texte(k.j['my_response']).isEmpty).length;

/// Nom affiché de l'organisation.
String nomOrganisation(Utilisateur u) => u.organisation.isNotEmpty ? u.organisation : u.universite.isNotEmpty ? u.universite : '${u.prenom} ${u.nom}'.trim();

class _Accueil extends ConsumerStatefulWidget {
  const _Accueil(this.aller);
  final ValueChanged<String> aller;
  @override
  ConsumerState<_Accueil> createState() => _AccueilState();
}

class _AccueilState extends ConsumerState<_Accueil> {
  late final AppLifecycleListener _vie = AppLifecycleListener(onResume: () {
    if (DateTime.now().difference(_lu) > const Duration(minutes: 1)) _actualiser().ignore();
  });
  DateTime _lu = DateTime.now();

  @override
  void initState() {
    super.initState();
    _vie;
  }

  @override
  void dispose() {
    _vie.dispose();
    super.dispose();
  }

  Future<void> _actualiser() async {
    _lu = DateTime.now();
    ref.invalidate(notificationsProvider);
    ref.invalidate(messagesProvider);
    await Future.wait<void>([
      ref.read(sessionProvider.notifier).actualiser(),
      ref.refresh(stageProvider.future),
      if (ref.read(moiProvider)?.role == 'entreprise') ref.refresh(emploisProvider.future),
    ]);
  }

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
    final c = context.c, ecole = u.role == 'universite', st = ref.watch(stageProvider), em = !ecole && peutUne(u, _voirEmplois) ? ref.watch(emploisProvider) : null, e = st.value, j = em?.value;
    final sources = <AsyncValue<Object?>>[st, ?em], panne = sources.where((x) => !x.hasValue && x.hasError && !x.isLoading).firstOrNull, attente = sources.any((x) => !x.hasValue && x.isLoading);
    String n(Object? source, int Function() f) => source == null ? '–' : '${f()}';
    final chiffres = ecole
        ? [
            if (u.peut('uni.dem.view')) Chiffre(n(e, () => nombre(e!.j['pending_requests'])), tr('Demandes de stage à traiter'), action: () => widget.aller('codes')),
            if (peutUne(u, _voirCotations)) Chiffre(n(e, () => nombre(e!.j['counts'])), tr('Cotations à traiter'), action: () => widget.aller('cotations')),
            if (peutUne(u, _voirCotations)) Chiffre(n(e, () => liste(e!.j['ongoing']).length), tr('Stages suivis'), action: () => widget.aller('cotations')),
            if (u.peut('uni.etu.view')) Chiffre(n(e, () => liste(e!.j['students']).length), tr('Étudiants'), action: () => widget.aller('codes')),
          ]
        : [
            if (u.peut('ent.offres.view')) Chiffre(n(j, () => mesOffres(j!, u).where((o) => o.j['statut'] == 'publiee' && o.ouverte).length), tr('Offres en ligne'), action: () => context.push(R.proOffres)),
            if (u.peut('ent.cand.view')) Chiffre(n(j, () => recues(j!).where((a) => !a.retiree && a.suivi == 'nouvelle').length), tr('Nouvelles candidatures'), action: () => widget.aller('candidatures')),
            if (peutUne(u, const ['ent.aca.decide', 'ent.stag.view'])) Chiffre(n(e, () => aAccueillir(e)), tr('Stagiaires à accueillir'), action: () => widget.aller('stagiaires')),
            if (u.peut('ent.stag.view')) Chiffre(n(e, () => nombre(e!.j['counts'])), tr('Stages à noter'), action: () => widget.aller('stagiaires')),
          ];
    final t = DateTime.now(), prochains = j == null || !u.peut('ent.agenda.view') ? const <RendezVous>[] : [for (final r in j.rendezVous) if (r.aVenir(t)) r];
    final nouvelles = j == null || !u.peut('ent.cand.view') ? const [] : recues(j).where((a) => !a.retiree && a.suivi == 'nouvelle').take(5).toList();
    final demandes = !ecole || e == null || !u.peut('uni.dem.view') ? const <Json>[] : liste(e.j['requests']).where((r) => r['status'] == 'pending_department').take(5).toList();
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
            Text(nomOrganisation(u), style: context.corps.copyWith(color: c.ink2)),
          ]),
          if (panne != null) ...[Alerte(messageErreur(panne.error), ton: Ton.erreur), Bouton(tr('Réessayer'), genre: Genre.secondaire, petit: true, action: _tirer)],
          if (attente) const Squelette(hauteur: 120),
          if (!attente)
            Column(spacing: 8, children: [
              for (var i = 0; i < chiffres.length; i += 2) IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [for (final x in chiffres.skip(i).take(2)) Expanded(child: x)])),
            ]),
          if (!ecole && u.peut('ent.offres.edit') && j != null && mesOffres(j, u).isEmpty) EtatVide(icone: 'bag', titre: tr('Publiez votre première offre'), texte: tr('Emploi ou stage : la Coordination vérifie les candidatures avant de vous les transmettre.'), action: Bouton(tr('Mes offres'), action: () => context.push(R.proOffres))),
          if (demandes.isNotEmpty) ...[
            TitrePartie(tr('Demandes de stage à traiter')),
            for (final r in demandes) Rangee(key: ValueKey(r['id']), icone: 'user', titre: texte(objet(r['student'])['name']), detail: texte(objet(r['student'])['filiere']), action: () => widget.aller('codes')),
          ],
          if (nouvelles.isNotEmpty) ...[
            TitrePartie(tr('Nouvelles candidatures')),
            for (final a in nouvelles) Rangee(key: ValueKey(a.id), icone: 'user', titre: a.nom, detail: j!.offre(a.offreId)?.titre, action: () => ouvrirPage(context, EcranDossierRecu(a.id))),
          ],
          if (prochains.isNotEmpty) ...[
            TitrePartie(tr('Prochains rendez-vous')),
            for (final r in prochains.take(3)) CarteRdv(r, coordination: true, suivi: () => ouvrirPage(context, EcranDossierRecu(r.candidatureId))),
          ],
          if (j != null && u.peut('ent.cand.view') && recues(j).isNotEmpty) _Graphiques([for (final a in recues(j)) if (!a.retiree) a]),
          if (ecole && e != null && nombre(e.j['pending_requests']) + nombre(e.j['counts']) == 0) EtatVide(icone: 'check', ton: Ton.ok, titre: tr('Tout est traité'), texte: tr('Aucune demande en attente.')),
        ]);
  }
}

/// Candidatures reçues par période, puis du dépôt à l'embauche.
class _Graphiques extends StatefulWidget {
  const _Graphiques(this.l);
  final List<CandidatureRecue> l;
  @override
  State<_Graphiques> createState() => _GraphiquesState();
}

class _GraphiquesState extends State<_Graphiques> {
  int _jours = 30;
  @override
  Widget build(BuildContext context) {
    final l = widget.l, c = context.c;
    int nb(Set<String> s) => l.where((a) => s.contains(a.suivi)).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
      Bloc(enfants: [
        Text(tr('Candidatures reçues'), style: Textes.subtitle.copyWith(color: c.ink)),
        Filtres(options: {'7': tr('7 jours'), '30': tr('30 jours'), '90': tr('90 jours')}, valeur: '$_jours', change: (v) => setState(() => _jours = int.parse(v))),
        Colonnes(Recrutement.serieDe([for (final a in l) ?a.recueLe], _jours), key: ValueKey(_jours)),
      ]),
      Bloc(enfants: [
        Text(tr('Du dépôt à l’embauche'), style: Textes.subtitle.copyWith(color: c.ink)),
        for (final (nom, n) in [(tr('Reçues'), l.length), (tr('Entretiens'), nb(const {'entretien', 'retenue'})), (tr('Retenues'), nb(const {'retenue'}))]) Jauge(libelle: nom, valeur: '$n', part: l.isEmpty ? 0 : n / l.length),
      ]),
    ]);
  }
}

class _Plus extends ConsumerWidget {
  const _Plus();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider);
    if (u == null) return const SizedBox();
    final ecole = u.role == 'universite', fils = filsNonLus(ref.watch(stageProvider).value);
    return Ecran(barre: Barre(tr('Plus')), ecart: 8, enfants: [
      TitrePartie(nomOrganisation(u)),
      if (!ecole && u.peut('ent.offres.view')) Rangee(icone: 'bag', titre: tr('Mes offres'), detail: tr('Créer, publier, clôturer'), action: () => context.push(R.proOffres)),
      if (!ecole && u.peut('ent.agenda.view')) Rangee(icone: 'clock', titre: tr('Rendez-vous'), detail: tr('Entretiens et convocations'), action: () => context.push(R.proAgenda)),
      if (u.peut(ecole ? 'uni.suivi.threads' : 'ent.etab.threads')) Rangee(icone: 'mail', titre: ecole ? tr('Maîtres de stage') : tr('Établissements'), detail: fils > 0 ? tr('Non lus : {n}', {'n': fils}) : tr('Échanges sur les stagiaires'), action: () => context.push(R.proFils)),
      if (ecole && u.peut('uni.rdv.manage')) Rangee(icone: 'clock', titre: tr('Rendez-vous des étudiants'), detail: tr('Accorder, accueillir, direction et horaires'), action: () => context.push(R.audiencePro)),
      if (u.peut('team.manage')) Rangee(icone: 'users', titre: tr('Équipe'), detail: tr('Inviter un collaborateur, choisir ses tâches'), action: () => context.push(R.proEquipe)),
      const SizedBox(height: 8),
      TitrePartie(tr('Informations')),
      Rangee(icone: 'news', titre: tr('Actualités'), detail: tr('Annonces, opportunités, sondages'), action: () => context.push(R.actualites)),
      Rangee(icone: 'board', titre: tr('e-Valve'), detail: ecole && u.peut('uni.valve.publish') ? tr('Publier des avis pour vos étudiants') : tr('Avis officiels'), action: () => context.push(R.valve)),
      const SizedBox(height: 8),
      TitrePartie(tr('Mon compte')),
      Rangee(icone: 'user', titre: isole('${u.prenom} ${u.nom}'.trim()), detail: u.fonction.isNotEmpty ? u.fonction : ecole ? tr('Université') : tr('Entreprise'), action: () => ouvrirCompte(context)),
    ]);
  }
}

/// Entretiens et convocations fixés par l'entreprise.
class EcranAgendaPro extends ConsumerStatefulWidget {
  const EcranAgendaPro({super.key});
  @override
  ConsumerState<EcranAgendaPro> createState() => _EcranAgendaProState();
}

class _EcranAgendaProState extends ConsumerState<EcranAgendaPro> {
  bool _anciens = false, _mois = false;

  Future<void> _annuler(RendezVous r) async {
    final m = await demanderMotif(context, titre: tr('Annuler ce rendez-vous ?'), texte: tr('{x} et la Coordination sont prévenus.', {'x': isole(r.etudiant)}), oui: tr('Annuler le rendez-vous'), modeles: [tr('Un empêchement nous oblige à reporter. Nous vous proposerons une autre date.')], max: 300, libelle: tr('Motif envoyé au candidat'));
    if (m != null && mounted) await agirEmploi(context, ref, (api) => api.post('/jobs/rendez-vous/${r.j['srv']}/annuler/', {'motif': m}), dit: tr('Rendez-vous annulé : le candidat est prévenu.'));
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final gere = ref.watch(moiProvider)?.peut('ent.agenda.manage') ?? false;
    return EcranCharge<Emplois>(
        etat: ref.watch(emploisProvider),
        titre: tr('Rendez-vous'),
        onglets: BandeOnglets(options: {'a': tr('À venir'), 'm': tr('Calendrier'), 'b': tr('Passés ou annulés')}, valeur: _mois ? 'm' : _anciens ? 'b' : 'a', change: (v) => setState(() {
              _mois = v == 'm';
              _anciens = v == 'b';
            })),
        retour: () => context.canPop() ? context.pop() : context.go(R.pro),
        recharger: () => ref.refresh(emploisProvider.future),
        enfants: (e) {
          final t = DateTime.now(), l = [for (final r in _anciens ? e.rendezVous.reversed : e.rendezVous) if (r.aVenir(t) != _anciens) r];
          Widget carte(RendezVous r) => CarteRdv(r, key: ValueKey(r.j['id']), coordination: true, suivi: e.candidature(r.candidatureId) == null ? null : () => ouvrirPage(context, EcranDossierRecu(r.candidatureId)), annuler: r.aVenir(t) && gere ? () => _annuler(r) : null);
          return [
            if (_mois) VueMois(e.rendezVous, carte: carte) else if (l.isEmpty) EtatVide(icone: 'clock', titre: _anciens ? tr('Aucun rendez-vous passé') : tr('Aucun rendez-vous à venir'), texte: tr('Fixez un entretien depuis la fiche d’un candidat.')),
            if (!_mois) for (final r in l) carte(r),
          ];
        });
  }
}
