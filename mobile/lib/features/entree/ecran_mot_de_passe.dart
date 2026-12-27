import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../inscription/saisie.dart';

/// Demande du lien par e-mail. Le nouveau mot de passe se choisit ensuite sur le site, ouvert par ce lien.
class EcranMotDePasse extends ConsumerStatefulWidget {
  const EcranMotDePasse({super.key});
  @override
  ConsumerState<EcranMotDePasse> createState() => _EcranMotDePasseState();
}

class _EcranMotDePasseState extends ConsumerState<EcranMotDePasse> {
  final _email = TextEditingController();
  bool _envoi = false, _envoye = false;
  String? _erreur;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _demander() async {
    if (_envoi) return;
    if (!emailValide(_email.text)) return setState(() => _erreur = tr('Saisissez une adresse e-mail valide.'));
    FocusManager.instance.primaryFocus?.unfocus();
    _envoi = true;
    setState(() => _erreur = null);
    try {
      await ref.read(apiProvider).post('/auth/password/forgot/', {'email': _email.text.trim()});
      if (mounted) setState(() => _envoye = true);
    } on ErreurApi catch (e) {
      if (mounted) setState(() => _erreur = tr(e.message));
    } finally {
      _envoi = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    void retour() => context.canPop() ? context.pop() : context.go(R.connexion);
    return Ecran(
      ecart: 20,
      barre: Barre('', retour: retour),
      enfants: [
        TitreEcran(tr('Mot de passe oublié')),
        if (_envoye) ...[
          Alerte(tr('Si un compte existe pour cette adresse, un lien vient d’être envoyé.')),
          Text(tr('Le lien est valable 1 heure. S’il n’arrive pas, regardez dans les courriers indésirables.')),
          Text(tr('Le lien s’ouvre dans le navigateur de votre téléphone.')),
          Bouton(tr('Retour à la connexion'), action: retour),
        ] else ...[
          Text(tr('Recevez un lien de réinitialisation.')),
          if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
          Champ(tr('E-mail'), controle: _email, clavier: TextInputType.emailAddress, remplissage: const [AutofillHints.email], action: TextInputAction.done, valider: _demander),
          Bouton(tr('Envoyer le lien'), action: _demander),
          Lien(tr('Retour à la connexion'), action: retour),
        ],
      ],
    );
  }
}
