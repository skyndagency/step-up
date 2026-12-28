import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/theme.dart';
import '../inscription/saisie.dart';
import 'google.dart';

/// Connexion par e-mail ou avec Google.
class EcranConnexion extends ConsumerStatefulWidget {
  const EcranConnexion({super.key});
  @override
  ConsumerState<EcranConnexion> createState() => _EcranConnexionState();
}

class _EcranConnexionState extends ConsumerState<EcranConnexion> {
  final _email = TextEditingController(), _mdp = TextEditingController();
  bool _garder = true, _envoi = false;
  String? _erreur;

  @override
  void dispose() {
    _mdp.clear();
    _email.dispose();
    _mdp.dispose();
    super.dispose();
  }

  Future<void> _entrer() async {
    if (_envoi) return;
    if (!emailValide(_email.text) || _mdp.text.isEmpty) return setState(() => _erreur = tr('Saisissez votre e-mail et votre mot de passe.'));
    FocusManager.instance.primaryFocus?.unfocus();
    _envoi = true;
    setState(() => _erreur = null);
    try {
      await ref.read(sessionProvider.notifier).connecter(_email.text, _mdp.text, garder: _garder);
      // La suite est automatique : le routeur ouvre l'espace de la personne.
      TextInput.finishAutofillContext();
    } on ErreurApi catch (e) {
      if (mounted) setState(() => _erreur = tr(e.message));
    } finally {
      _envoi = false;
    }
  }

  @override
  Widget build(BuildContext context) => Ecran(
        ecart: 20,
        barre: Barre('', retour: () => context.canPop() ? context.pop() : context.go(R.bienvenue)),
        enfants: [
          TitreEcran(tr('Connexion')),
          if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
          AutofillGroup(
            onDisposeAction: AutofillContextAction.cancel,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
              Champ(tr('E-mail'), controle: _email, clavier: TextInputType.emailAddress, remplissage: const [AutofillHints.username, AutofillHints.email]),
              Champ(tr('Mot de passe'), controle: _mdp, secret: true, remplissage: const [AutofillHints.password], action: TextInputAction.done, valider: _entrer),
              // Côte à côte si la place le permet, sinon l'un sous l'autre.
              Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
                IntrinsicWidth(child: Coche(tr('Rester connecté'), valeur: _garder, change: (v) => setState(() => _garder = v))),
                Lien(tr('Mot de passe oublié ?'), action: () => context.push(R.motDePasse)),
              ]),
            ]),
          ),
          Bouton(tr('Se connecter'), action: _entrer),
          BoutonGoogle(garder: _garder, erreur: (m) => setState(() => _erreur = m)),
          Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
            Text(tr('Pas encore de compte ?'), style: context.corps.copyWith(color: context.c.ink2)),
            Lien(tr('Créer un compte'), action: () => context.pushReplacement(R.inscription)),
          ]),
        ],
      );
}
