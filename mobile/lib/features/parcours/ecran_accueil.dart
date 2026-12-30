import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/modeles.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../campagnes/scanner_cp.dart';
import '../auditoire/auditoire.dart';
import '../carte/carte_face.dart';
import '../scanner/ecran_scanner.dart';
import '../scanner/scanner.dart';
import '../menu/cadre.dart';
import '../notifications/notifications.dart';
import '../../core/lecture.dart' show isole;
import '../inscription/parrain.dart';
import '../profil/photo_profil.dart';
import '../messages/messages.dart';
import 'bloc_parcours.dart';
import 'fenetre_compte.dart';
import 'parcours.dart';

String _message(Object? e) => e is ErreurApi ? tr(e.message) : tr('La demande n’a pas abouti.');

class EcranAccueil extends ConsumerStatefulWidget {
  const EcranAccueil({super.key});
  @override
  ConsumerState<EcranAccueil> createState() => _EcranAccueilState();
}

class _EcranAccueilState extends ConsumerState<EcranAccueil> {
  late final AppLifecycleListener _vie;
  Future<void>? _enCours;
  bool _parcours = false, _demandee = false;
  Timer? _validation;

  @override
  void initState() {
    super.initState();
    _vie = AppLifecycleListener(onResume: () => _actualiser().ignore());
    // Validée pendant que l'écran est ouvert : le matricule arrive, puis la photo est demandée.
    _validation = Timer.periodic(const Duration(seconds: 30), (_) {
      if (ref.read(moiProvider)?.inscription == 'attente' && WidgetsBinding.instance.lifecycleState != AppLifecycleState.paused) _actualiser().ignore();
    });
    relierParrain(ref.read(apiProvider)).then((nom) {
      if (nom != null && mounted) dire(context, tr('Invitation de {x} enregistrée', {'x': isole(nom)}));
    }).ignore();
  }

  @override
  void dispose() {
    _validation?.cancel();
    _vie.dispose();
    super.dispose();
  }

  /// Une seule actualisation à la fois : compte, carte et compteur.
  Future<void> _actualiser() {
    if (_enCours != null) return _enCours!;
    ref.invalidate(notificationsProvider);
    ref.invalidate(entreesProvider);
    ref.invalidate(auditoireProvider);
    ref.invalidate(photoProfilProvider);
    return _enCours = Future.wait<void>([ref.read(sessionProvider.notifier).actualiser(), ref.refresh(carteProvider.future)]).then<void>((_) {}).whenComplete(() => _enCours = null);
  }

  Future<void> _tirer() async {
    try {
      await _actualiser();
    } catch (e) {
      if (mounted) dire(context, _message(e));
    }
  }

  /// Une fois par ouverture de l'accueil, et pas dans les 24 heures qui suivent « Plus tard ».
  Future<void> _demanderPhoto() async {
    if (_demandee) return;
    _demandee = true;
    if (await photoRemise(ref.read(apiProvider)) || !mounted) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) {
      _demandee = false;
      return;
    }
    await demanderPhotoProfil(context);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider);
    if (u == null) return const Scaffold();
    final photo = ref.watch(photoProfilProvider).value;
    if (photo?.demander ?? false) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _demanderPhoto() : null);
    final c = context.c, carte = ref.watch(carteProvider), cadre = DansCadre.de(context) != null;
    final pret = !attendCarte(u) || carte.hasValue;
    return Ecran(
      barre: Barre(cadre ? tr('Accueil') : null,
          fin: cadre ? null : Row(mainAxisSize: MainAxisSize.min, children: [const Cloche(), BoutonIcone('user', libelle: tr('Mon compte'), action: () => ouvrirCompte(context))]),
          onglets: BandeOnglets(options: {'jour': tr('Aujourd’hui'), 'parcours': tr('Mon parcours')}, valeur: _parcours ? 'parcours' : 'jour', change: (v) => setState(() => _parcours = v == 'parcours'))),
      rafraichir: _tirer,
      enfants: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
          Semantics(header: true, child: Text(tr('Bonjour {x}.', {'x': u.prenom}), style: Textes.display.copyWith(color: c.ink))),
          Text(jourComplet(DateTime.now()), style: Textes.caption.copyWith(color: c.ink3)),
        ]),
        if (pret)
          ..._parcours ? [BlocParcours(calculerParcours(u, carte.value))] : [..._contenu(context, u, calculerParcours(u, carte.value), carte.value?.carte), if (photo?.demander ?? false) const RappelPhoto(), if (u.inscrit) const _DevenirCp(), if (!u.inscrit) Alerte(tr('Les menus avec un cadenas s’ouvriront après la validation de votre inscription.'), icone: 'lock'), if (u.inscription == 'attente') ...[Text(tr('Votre CP a lancé une campagne ? Scannez son QR code : votre inscription est validée aussitôt.'), style: context.corps.copyWith(color: c.ink2)), const BoutonScannerCp()], const RangeeScanner(), if (u.inscrit) const _DerniersMessages()]
        else if (carte.hasError)
          Bloc(enfants: [Alerte(_message(carte.error), ton: Ton.erreur), Bouton(tr('Réessayer'), genre: Genre.secondaire, action: _tirer)])
        else ...const [Squelette(hauteur: 200), Squelette(hauteur: 280)],
      ],
    );
  }

  List<Widget> _contenu(BuildContext context, Utilisateur u, Parcours p, CarteMembre? carte) {
    final c = context.c;
    Widget note(String t) => Text(t, style: Textes.caption.copyWith(color: c.ink3));
    final confirmation = p.confirme
        ? Alerte(tr('Inscription confirmée par votre CP : votre matricule est définitif.'), ton: Ton.ok)
        : Alerte(tr('Prière de contacter votre CP pour une seconde validation. Demandez-lui de vous accepter dans le groupe de votre auditoire.'), ton: Ton.attente, icone: 'users');
    return switch (p.situation) {
      Situation.demande => [
          _Action(sur: tr('Matricule STEP-Up'), titre: tr('Demande envoyée'), texte: tr('Votre demande de matricule est entre les mains de la Coordination. Vous serez prévenu(e) dès sa validation.'), etiquette: Etiquette(tr('En attente'), ton: Ton.attente)),
        ],
      Situation.corriger => [
          _Action(
              sur: tr('Matricule STEP-Up'),
              titre: tr('Inscription à corriger'),
              texte: u.inscriptionNote.isEmpty ? tr('La Coordination demande une correction de votre inscription.') : tr('Message de la Coordination : « {x} »', {'x': u.inscriptionNote}),
              etiquette: Etiquette(tr('À corriger'), ton: Ton.erreur),
              suite: Bouton(tr('Corriger mon profil'), icone: 'pen', action: () {
                context.push(R.corriger);
              })),
        ],
      Situation.matricule => [
          Bloc(enfants: [
            _Sur(tr('Mon matricule STEP-Up')),
            Align(alignment: AlignmentDirectional.centerStart, child: PastilleMatricule(u.matricule!, mention: p.confirme ? u.mention : tr('À valider'), ton: p.confirme ? Ton.info : Ton.attente)),
            note(tr('Unique et valable à vie : CV, Cohorte, carte de membre et entrées aux activités.')),
          ]),
          if (p.confirme) ...[
            confirmation,
            _Action(sur: tr('À faire maintenant'), titre: tr('Déposez votre dossier Cohorte'), texte: tr('Remplissez et déposez votre candidature à la Cohorte : votre carte est générée aussitôt.'), suite: Bouton(tr('Ouvrir mon dossier'), icone: 'pen', action: () {
              context.push(R.cohorte);
            })),
          ] else
            _Action(sur: tr('À faire maintenant'), titre: tr('Contactez votre CP'), texte: tr('Demandez à votre chef de promotion de vous accepter dans le groupe de votre auditoire.'), suite: Bouton(tr('Rejoindre mon auditoire'), icone: 'users', action: () {
              context.push(R.auditoire);
            })),
        ],
      Situation.regler => [
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
            CarteFace(carte!),
            Bouton(tr('Payer ma carte · {m}', {'m': montant(carte.prix, carte.devise)}), icone: 'card', action: () {
              context.push(R.payer(carte.codePaiement));
            }),
            Text(tr('Après paiement, la carte s’ouvre en grand, avec son QR code.'), textAlign: TextAlign.center, style: Textes.caption.copyWith(color: c.ink3)),
          ]),
          confirmation,
        ],
      Situation.debloquee => [
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
            Semantics(button: true, child: GestureDetector(onTap: () => context.push(R.carte), child: CarteFace(carte!))),
            Bouton(tr('Présenter ma carte'), icone: 'scan', action: () {
              context.push(R.carte);
            }),
          ]),
          confirmation,
        ],
    };
  }
}

/// La promotion de l'étudiant n'a pas encore de CP : le chemin vers la candidature.
class _DevenirCp extends ConsumerWidget {
  const _DevenirCp();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(auditoireProvider).value?.cpLibre != true) return const SizedBox.shrink();
    return Bloc(enfants: [
      TitrePartie(tr('Votre promotion n’a pas encore de CP ?'), petit: true),
      Text(tr('Portez-vous candidat : confirmez votre promotion, puis touchez « Me porter candidat ». La Coordination valide chaque chef.'), style: context.corps.copyWith(color: context.c.ink2)),
      Bouton(tr('Devenir chef de promotion'), genre: Genre.secondaire, icone: 'users', action: () {
        context.push(R.auditoire);
      }),
    ]);
  }
}

/// Les trois derniers messages reçus. Rien ne s'affiche tant qu'ils ne sont pas lus sur le serveur.
class _DerniersMessages extends ConsumerWidget {
  const _DerniersMessages();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = (ref.watch(messagesProvider).value?.dans(Dossier.recus) ?? const <Courrier>[]).take(3).toList();
    if (l.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
      Row(children: [Expanded(child: TitrePartie(tr('Derniers messages'))), Lien(tr('Tout voir'), action: () => context.push(R.messages))]),
      for (final m in l) Rangee(icone: 'mail', titre: m.sujet, detail: [if (!m.lu) tr('Non lu'), isole(m.expediteur), jour(lireDate(m.date))].join(' · '), action: () => context.push(R.messages)),
    ]);
  }
}

class _Sur extends StatelessWidget {
  const _Sur(this.texte);
  final String texte;
  @override
  Widget build(BuildContext context) => Text(texte.toUpperCase(), style: Textes.overline.copyWith(color: context.c.ink3));
}

/// L'action du moment : une seule à la fois.
class _Action extends StatelessWidget {
  const _Action({required this.sur, required this.titre, required this.texte, this.etiquette, this.suite});
  final String sur, titre, texte;
  final Widget? etiquette, suite;
  @override
  Widget build(BuildContext context) => Bloc(accent: true, enfants: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Flexible(child: _Sur(sur)), if (etiquette != null) ...[const SizedBox(width: 8), Flexible(child: etiquette!)]]),
        Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
          Semantics(header: true, child: Text(titre, style: Textes.title.copyWith(color: context.c.ink))),
          Text(texte, style: context.corps.copyWith(color: context.c.ink2)),
        ]),
        ?suite,
      ]);
}
