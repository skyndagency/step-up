import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/config.dart';
import '../../core/langue.dart';
import '../../core/session.dart';
import '../../core/telephone.dart';
import '../../design/composants.dart';

void ouvrirSuppression(NavigatorState nav) => nav.push(MaterialPageRoute<void>(builder: (_) => const EcranSuppression()));

/// Suppression du compte : immédiate pour un étudiant, simple demande pour les autres (d'autres personnes en dépendent).
class EcranSuppression extends ConsumerStatefulWidget {
  const EcranSuppression({super.key});
  @override
  ConsumerState<EcranSuppression> createState() => _EcranSuppressionState();
}

class _EcranSuppressionState extends ConsumerState<EcranSuppression> {
  final _mdp = TextEditingController();

  /// Lus une fois : la session se ferme pendant que la page est encore là. Sans mot de passe (compte Google), l'adresse e-mail confirme.
  late final bool _etudiant = ref.read(moiProvider)?.etudiant ?? false, _avecMdp = ref.read(moiProvider)?.aUnMotDePasse ?? true;
  bool _envoi = false;
  String? _erreur, _transmise;

  @override
  void dispose() {
    _mdp.clear();
    _mdp.dispose();
    super.dispose();
  }

  Future<void> _supprimer() async {
    if (_envoi) return;
    if (_mdp.text.trim().isEmpty) return setState(() => _erreur = _avecMdp ? tr('Saisissez votre mot de passe.') : tr('Saisissez exactement l’adresse e-mail de votre compte.'));
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    final session = ref.read(sessionProvider.notifier), nav = Navigator.of(context);
    try {
      final r = await ref.read(apiProvider).post('/auth/account/delete/', {_avecMdp ? 'password' : 'confirm': _mdp.text}) as Json;
      if (r['deleted'] == true) {
        // La page se ferme d'abord : après la fermeture de la session, le retour retirerait l'écran de bienvenue.
        if (mounted) nav.pop();
        await session.deconnecter(); // efface aussi ce que ce téléphone gardait
        messager.currentState?.showSnackBar(SnackBar(content: Text(tr('Votre compte est supprimé.'))));
      } else if (mounted) {
        setState(() => _transmise = '${r['detail']}');
      }
    } on ErreurApi catch (e) {
      if (mounted) setState(() => _erreur = tr(e.champs['password'] ?? e.champs['confirm'] ?? e.message));
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = _etudiant;
    void retour() => Navigator.pop(context);
    return Ecran(
      ecart: 20,
      barre: Barre('', retour: retour),
      enfants: [
        TitreEcran(tr('Supprimer mon compte')),
        if (_transmise != null) ...[
          Alerte(tr(_transmise!)),
          Bouton(tr('Fermer'), action: retour),
        ] else ...[
          if (e) ...[
            Alerte(tr('C’est définitif : le compte ne pourra pas être récupéré.'), ton: Ton.erreur),
            Text(tr('Effacé tout de suite : votre nom, votre e-mail, votre téléphone, votre CV, vos photos, vos pièces d’identité et vos candidatures.')),
            Text(tr('Gardé sans votre nom : paiements, billets, points, participation aux élections et messages déjà envoyés.')),
            Text(tr('Gardé avec votre nom : seulement les stages déjà cotés et transmis à l’université, comme documents officiels.')),
          ] else
            Text(tr('Votre demande est transmise à l’administration de STEP-Up, car d’autres personnes dépendent de ce compte.')),
          Lien(tr('En savoir plus'), action: () => ouvrirDehors(Uri.parse('$siteUrl/suppression-compte.html'))),
          if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
          Champ(_avecMdp ? tr('Confirmez avec votre mot de passe') : tr('Confirmez avec votre adresse e-mail'), controle: _mdp, secret: _avecMdp, clavier: _avecMdp ? null : TextInputType.emailAddress, action: TextInputAction.done),
          Bouton(e ? tr('Oui, supprimer définitivement') : tr('Envoyer la demande'), genre: Genre.danger, action: _envoi ? null : _supprimer),
          Bouton(tr('Annuler'), genre: Genre.discret, action: retour),
        ],
      ],
    );
  }
}
