import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/langue.dart';
import '../../design/composants.dart';

/// Le serveur n'envoie pas encore de lien de réinitialisation : l'écran le dit et oriente vers la Coordination.
class EcranMotDePasse extends StatelessWidget {
  const EcranMotDePasse({super.key});
  @override
  Widget build(BuildContext context) {
    void retour() => context.canPop() ? context.pop() : context.go(R.connexion);
    return Scaffold(
      appBar: Barre('', retour: retour),
      body: SafeArea(
          child: EtatVide(
              icone: 'key',
              titre: tr('Mot de passe oublié'),
              texte: tr('La réinitialisation par e-mail n’est pas encore disponible. Contactez la Coordination STEP-Up pour retrouver l’accès à votre compte.'),
              action: Bouton(tr('Retour à la connexion'), action: retour))),
    );
  }
}
