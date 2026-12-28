import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/theme.dart';
import '../inscription/ecran_inscription.dart';
import '../inscription/ecran_organisation.dart';
import 'campagnes.dart';

/// Campagne ouverte sans être connecté (QR code de l'affiche, ou code saisi) : créer son compte, ou se connecter. L'adhésion suit la connexion.
class EcranRejoindre extends ConsumerStatefulWidget {
  const EcranRejoindre({super.key, this.code = ''});
  final String code;
  @override
  ConsumerState<EcranRejoindre> createState() => _EcranRejoindreState();
}

class _EcranRejoindreState extends ConsumerState<EcranRejoindre> {
  late final _saisie = TextEditingController(text: widget.code);
  late String _code = codeCampagne(widget.code);
  String? _erreur;
  @override
  void dispose() {
    _saisie.dispose();
    super.dispose();
  }

  void _chercher() {
    final c = codeCampagne(_saisie.text);
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _erreur = c.isEmpty ? tr('Saisissez le code de l’affiche.') : null;
      if (c == _code) ref.invalidate(campagneProvider(c));
      _code = c;
    });
  }

  void _creer(Json k) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => k['audience'] == 'etudiant' ? EcranInscription(campagne: k) : EcranInscriptionOrganisation(campagne: k)));

  void _connecter() {
    ref.read(liensProvider).garder(R.campagne(_code));
    context.push(R.connexion);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final etat = _code.isEmpty ? null : ref.watch(campagneProvider(_code)), k = etat?.value, ouverte = k?['open'] == true;
    return Ecran(
        ecart: 16,
        barre: Barre(tr('Campagne d’inscription'), retour: () => context.canPop() ? context.pop() : context.go(R.bienvenue)),
        pied: [
          if (ouverte) Bouton(tr('Créer mon compte'), action: () => _creer(k!)),
          if (k != null) Bouton(tr('J’ai déjà un compte'), genre: Genre.secondaire, action: _connecter),
        ],
        enfants: [
          if (k == null) ...[
            TitreEcran(tr('Code de la campagne'), texte: tr('Il est écrit sous le QR code de l’affiche. Vous pouvez aussi coller le lien.')),
            Champ(tr('Code ou lien'), controle: _saisie, icone: 'search', capitales: TextCapitalization.characters, action: TextInputAction.search, valider: _chercher, erreur: _erreur),
            Bouton(tr('Rechercher'), genre: Genre.secondaire, action: _chercher),
          ],
          if (etat != null && etat.isLoading) const Squelette(hauteur: 120) else if (etat != null && etat.hasError) Alerte(messageErreur(etat.error), ton: Ton.erreur),
          if (k != null) ...[
            FicheCampagne(k),
            if (ouverte)
              Text(
                  switch (k['audience']) {
                    'entreprise' => tr('Identifiez votre entreprise pour recevoir les demandes de stage. Si elle est déjà sur STEP-Up, vous rejoindrez son équipe.'),
                    'universite' => tr('Identifiez votre administration : vous représentez le département des stages de votre établissement.'),
                    _ => tr('Créez votre compte étudiant en quelques minutes : votre inscription est validée aussitôt.'),
                  },
                  style: context.corps.copyWith(color: context.c.ink2))
            else
              Alerte(tr(texte(k['message'])), ton: Ton.attente),
          ],
        ]);
  }
}

/// Nom, description et auditoire d'une campagne.
class FicheCampagne extends StatelessWidget {
  const FicheCampagne(this.k, {super.key});
  final Json k;
  @override
  Widget build(BuildContext context) {
    final c = context.c, a = k['auditoire'] == null ? null : objet(k['auditoire']);
    return Bloc(accent: true, enfants: [
      TitrePartie(texte(k['name'])),
      if (texte(k['description']).isNotEmpty) Text(texte(k['description']), style: context.corps.copyWith(color: c.ink2)),
      if (a != null) Text(tr('Auditoire : {x}', {'x': isole(texte(a['name']))}), style: context.corps.copyWith(color: c.ink2)),
      if (a != null && texte(a['chef']).isNotEmpty) Text(tr('CP : {x}', {'x': isole(texte(a['chef']))}), style: context.corps.copyWith(color: c.ink2)),
      if (texte(k['ends_at']).isNotEmpty) Text(tr('Jusqu’au {x}', {'x': moment(k['ends_at'])}), style: context.corps.copyWith(color: c.ink3)),
    ]);
  }
}

/// Suite donnée à la recherche d'un compte existant.
enum Reconnu { nouveau, adressePrise, arret }

/// Avant de créer un compte : le serveur cherche si la personne est déjà membre, et l'écran « Est-ce vous ? » le demande.
Future<Reconnu> chercherMembre(BuildContext context, WidgetRef ref, {required String code, required Json reponses, required String motDePasse, String naissance = ''}) async {
  final Json m;
  try {
    m = objet(await ref.read(apiProvider).post('/campagnes/c/${Uri.encodeComponent(code)}/match/', reponses));
  } on ErreurApi {
    return Reconnu.nouveau; // Une adresse déjà prise sera refusée à la création.
  }
  if (m['match'] != true) return Reconnu.nouveau;
  if (!context.mounted) return Reconnu.arret;
  final non = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => _EcranEstCeVous(code, m, motDePasse, naissance)));
  return non != true ? Reconnu.arret : m['by'] == 'email' ? Reconnu.adressePrise : Reconnu.nouveau;
}

class _EcranEstCeVous extends ConsumerStatefulWidget {
  const _EcranEstCeVous(this.code, this.m, this.motDePasse, this.naissance);
  final String code, motDePasse, naissance;
  final Json m;
  @override
  ConsumerState<_EcranEstCeVous> createState() => _EcranEstCeVousState();
}

class _EcranEstCeVousState extends ConsumerState<_EcranEstCeVous> {
  final _mdp = TextEditingController();
  bool _demande = false;
  String? _erreur;
  @override
  void dispose() {
    _mdp
      ..clear()
      ..dispose();
    super.dispose();
  }

  /// D'abord avec le mot de passe du formulaire ; s'il n'est pas celui du compte, on demande celui du compte.
  Future<void> _ouvrir(String mdp) async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _erreur = null);
    final liens = ref.read(liensProvider), session = ref.read(sessionProvider.notifier);
    try {
      final d = objet(await ref.read(apiProvider).post('/campagnes/c/${Uri.encodeComponent(widget.code)}/claim/', {'ref': widget.m['ref'], 'password': mdp}));
      liens.adherer(widget.code, naissance: widget.naissance);
      await session.connecter(texte(d['email']), mdp);
      TextInput.finishAutofillContext();
    } on ErreurApi catch (e) {
      liens.oublier();
      if (mounted) {
        setState(() {
          if (e.code == 401 && !_demande) {
            _demande = true;
          } else {
            _erreur = messageErreur(e);
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    return Ecran(
        ecart: 16,
        barre: Barre(tr('Est-ce vous ?'), retour: () => Navigator.pop(context)),
        pied: [
          if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
          Bouton(_demande ? tr('Ouvrir mon compte') : tr('Oui, c’est moi'), action: () => _ouvrir(_demande ? _mdp.text : widget.motDePasse)),
          Bouton(tr('Non, ce n’est pas moi'), genre: Genre.discret, action: () => Navigator.pop(context, true)),
        ],
        enfants: [
          TitreEcran(tr('Vous êtes peut-être déjà membre'), texte: tr('Un compte STEP-Up correspond à vos réponses.')),
          Recu([(tr('Prénom'), isole(texte(widget.m['first_name']))), (tr('E-mail'), sens(texte(widget.m['email_hint'])))]),
          if (_demande) ...[
            Text(tr('Pour ouvrir votre compte, saisissez le mot de passe de votre compte STEP-Up.'), style: context.corps.copyWith(color: context.c.ink2)),
            Champ(tr('Mot de passe de votre compte'), controle: _mdp, secret: true, remplissage: const [AutofillHints.password], action: TextInputAction.done, valider: () => _ouvrir(_mdp.text)),
            Lien(tr('Mot de passe oublié ?'), action: () => context.push(R.motDePasse)),
          ],
        ]);
  }
}
