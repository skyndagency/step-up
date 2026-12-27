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
import '../carte/carte_face.dart';
import 'bloc_parcours.dart';
import 'fenetre_compte.dart';
import 'parcours.dart';

/// Nombre de notifications non lues. En cas de panne, le compteur n'est simplement pas montré.
final nonLuesProvider = FutureProvider.autoDispose<int>((ref) async {
  if (ref.watch(moiProvider.select((u) => u?.id)) == null) return 0;
  final d = await ref.read(apiProvider).get('/notifications/') as Json;
  return (d['unread'] as num?)?.toInt() ?? 0;
}, retry: (_, _) => null);

String _message(Object? e) => e is ErreurApi ? tr(e.message) : tr('La demande n’a pas abouti.');

class EcranAccueil extends ConsumerStatefulWidget {
  const EcranAccueil({super.key});
  @override
  ConsumerState<EcranAccueil> createState() => _EcranAccueilState();
}

class _EcranAccueilState extends ConsumerState<EcranAccueil> {
  late final AppLifecycleListener _vie;
  Future<void>? _enCours;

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

  /// Une seule actualisation à la fois : compte, carte et compteur.
  Future<void> _actualiser() {
    if (_enCours != null) return _enCours!;
    ref.invalidate(nonLuesProvider);
    return _enCours = Future.wait<void>([ref.read(sessionProvider.notifier).actualiser(), ref.refresh(carteProvider.future)]).then<void>((_) {}).whenComplete(() => _enCours = null);
  }

  Future<void> _tirer() async {
    try {
      await _actualiser();
    } catch (e) {
      if (mounted) dire(context, _message(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider);
    if (u == null) return const Scaffold();
    final c = context.c, carte = ref.watch(carteProvider), nonLues = ref.watch(nonLuesProvider).value ?? 0;
    final pret = !attendCarte(u) || carte.hasValue;
    return Ecran(
      barre: Barre(null, fin: Row(mainAxisSize: MainAxisSize.min, children: [_Cloche(nonLues), BoutonIcone('user', libelle: tr('Mon compte'), action: () => ouvrirCompte(context))])),
      rafraichir: _tirer,
      enfants: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
          Semantics(header: true, child: Text(tr('Bonjour {x}.', {'x': u.prenom}), style: Textes.display.copyWith(color: c.ink))),
          Text(jourComplet(DateTime.now()), style: Textes.caption.copyWith(color: c.ink3)),
        ]),
        if (pret)
          ...[..._contenu(context, u, calculerParcours(u, carte.value), carte.value?.carte), _documents(context, u, depose: carte.value?.carte != null)]
        else if (carte.hasError)
          Bloc(enfants: [Alerte(_message(carte.error), ton: Ton.erreur), Bouton(tr('Réessayer'), genre: Genre.secondaire, action: _tirer)])
        else ...const [Squelette(hauteur: 200), Squelette(hauteur: 280)],
        Text(tr('Notifications, auditoire et activités : pour l’instant sur stepup.oyobiso.org.'), textAlign: TextAlign.center, style: Textes.caption.copyWith(color: c.ink3)),
      ],
    );
  }

  /// Dossier Cohorte, CV, offres, stage et rendez-vous, accessibles à tout moment.
  Widget _documents(BuildContext context, Utilisateur u, {required bool depose}) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
        if (attendCarte(u)) Rangee(icone: 'inbox', titre: tr('Dossier Cohorte'), detail: depose ? tr('Suivre ma candidature') : tr('Remplir et déposer ma candidature'), action: () => context.push(R.cohorte)),
        Rangee(icone: 'cv', titre: tr('Mon CV'), detail: tr('Modifier, télécharger en PDF, partager'), action: () => context.push(R.cv)),
        const SizedBox(height: 8),
        TitrePartie(tr('Stage et emploi')),
        Rangee(icone: 'bag', titre: tr('Offres et candidatures'), detail: tr('Chercher une offre, postuler, suivre'), action: () => context.push(R.emplois)),
        Rangee(icone: 'key', titre: tr('Stage académique'), detail: tr('Demander mon code, ma lettre, ma cotation'), action: () => context.push(R.stage)),
        Rangee(icone: 'clock', titre: tr('Mes rendez-vous'), detail: tr('Entretiens et convocations'), action: () => context.push(R.rendezVous)),
      ]);

  List<Widget> _contenu(BuildContext context, Utilisateur u, Parcours p, CarteMembre? carte) {
    final c = context.c;
    Widget note(String t) => Text(t, style: Textes.caption.copyWith(color: c.ink3));
    final confirmation = p.confirme
        ? Alerte(tr('Inscription confirmée par votre CP : votre matricule est définitif.'), ton: Ton.ok)
        : Alerte(tr('Prière de contacter votre CP pour une seconde validation. Demandez-lui de vous accepter dans le groupe de votre auditoire.'), ton: Ton.attente, icone: 'users');
    return switch (p.situation) {
      Situation.demande => [
          _Action(sur: tr('Matricule STEP-Up'), titre: tr('Demande envoyée'), texte: tr('Votre demande de matricule est entre les mains de la Coordination. Vous serez prévenu(e) dès sa validation.'), etiquette: Etiquette(tr('En attente'), ton: Ton.attente)),
          BlocParcours(p),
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
          BlocParcours(p),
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
            _Action(sur: tr('À faire maintenant'), titre: tr('Contactez votre CP'), texte: tr('Demandez à votre chef de promotion de vous accepter dans le groupe de votre auditoire.'), suite: note(tr('Votre auditoire se consulte pour l’instant sur stepup.oyobiso.org.'))),
          BlocParcours(p),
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
          BlocParcours(p),
        ],
      Situation.debloquee => [
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
            Semantics(button: true, child: GestureDetector(onTap: () => context.push(R.carte), child: CarteFace(carte!))),
            Bouton(tr('Présenter ma carte'), icone: 'scan', action: () {
              context.push(R.carte);
            }),
          ]),
          confirmation,
          BlocParcours(p),
        ],
    };
  }
}

/// Cloche et compteur, sans action : la liste des notifications n'existe pas encore dans l'application.
class _Cloche extends StatelessWidget {
  const _Cloche(this.nombre);
  final int nombre;
  @override
  Widget build(BuildContext context) => Semantics(
      label: tr('Notifications non lues : {n}', {'n': nombre}),
      excludeSemantics: true,
      child: SizedBox.square(
          dimension: 48,
          child: Stack(alignment: Alignment.center, children: [Icone('bell', couleur: context.c.ink2), if (nombre > 0) PositionedDirectional(top: 6, end: 4, child: Compteur(nombre))])));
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
