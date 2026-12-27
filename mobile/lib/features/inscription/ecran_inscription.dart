import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/reference.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'saisie.dart';
import 'sections.dart';

/// Champs du serveur, par étape : une erreur ramène à l'étape de son champ.
const _champs = [
  ['last_name', 'postnom', 'first_name'],
  ['email', 'telephone', 'pays', 'ville'],
  ['universite', 'niveau', 'filiere', 'vacation'],
  ['password', 'password_confirm'],
];

/// Inscription d'un étudiant en quatre étapes courtes (même formulaire que le site).
class EcranInscription extends ConsumerStatefulWidget {
  const EcranInscription({super.key});
  @override
  ConsumerState<EcranInscription> createState() => _EcranInscriptionState();
}

class _EcranInscriptionState extends ConsumerState<EcranInscription> {
  final _s = Saisie();
  int _etape = 0;
  bool _envoi = false;
  String? _message;

  @override
  void dispose() {
    _s.liberer();
    super.dispose();
  }

  void _maj() => setState(() {});

  void _aller(int etape) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _etape = etape;
      _message = null;
    });
  }

  void _retour() {
    if (_envoi) return;
    if (_etape > 0) {
      _s.erreurs.clear();
      _aller(_etape - 1);
    } else {
      context.canPop() ? context.pop() : context.go(R.bienvenue);
    }
  }

  void _continuer() {
    final ok = _s.retenir(switch (_etape) { 0 => _s.controlerIdentite(), 1 => _s.controlerContact(avecEmail: true), _ => _s.controlerEtudes() });
    if (ok) return _aller(_etape + 1);
    _maj();
    _s.montrerErreur();
  }

  Future<void> _creer() async {
    if (_envoi) return;
    if (!_s.retenir(_s.controlerMotDePasse())) {
      _maj();
      return _s.montrerErreur();
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _envoi = true;
      _message = null;
    });
    try {
      await ref.read(sessionProvider.notifier).inscrire({..._s.champs(), 'email': _s.email.text.trim(), 'password': _s.mdp.text, 'password_confirm': _s.mdp2.text});
      // La suite est automatique : le routeur ouvre l'accueil.
      TextInput.finishAutofillContext();
    } on ErreurApi catch (e) {
      if (!mounted) return;
      final message = _s.recevoir(e, _champs.expand((x) => x)), etape = _champs.indexWhere((x) => x.any(_s.erreurs.containsKey));
      if (etape >= 0) _aller(etape);
      setState(() => _message = message);
      _s.montrerErreur();
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(referenceProvider); // listes prêtes avant l'étape 2
    final derniere = _etape == 3;
    return PopScope(
      canPop: _etape == 0 && !_envoi,
      onPopInvokedWithResult: (sorti, _) {
        if (!sorti) _retour();
      },
      child: AutofillGroup(
        onDisposeAction: AutofillContextAction.cancel,
        child: Ecran(
          key: ValueKey(_etape), // chaque étape commence en haut
          ecart: 20,
          marge: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          barre: Barre(tr('Créer un compte'), retour: _retour),
          pied: [derniere ? Bouton(tr('Créer mon compte'), action: _creer) : Bouton(tr('Continuer'), action: _continuer)],
          enfants: [
            _Progression(_etape),
            if (_message != null) Alerte(_message!, ton: Ton.erreur),
            ...switch (_etape) {
              0 => [TitreEcran(tr('Qui êtes-vous ?'), texte: tr('Écrivez vos noms comme sur votre carte d’étudiant.')), SectionIdentite(_s, _maj)],
              1 => [TitreEcran(tr('Comment vous joindre ?')), SectionContact(_s, _maj, avecEmail: true)],
              2 => [TitreEcran(tr('Vos études'), texte: tr('Votre chef de promotion s’en servira pour vous confirmer.')), SectionEtudes(_s, _maj)],
              _ => [TitreEcran(tr('Protégez votre compte')), SectionMotDePasse(_s, _maj)],
            },
          ],
        ),
      ),
    );
  }
}

class _Progression extends StatelessWidget {
  const _Progression(this.etape);
  final int etape;
  @override
  Widget build(BuildContext context) {
    final c = context.c, noms = [tr('Identité'), tr('Contact'), tr('Études'), tr('Mot de passe')];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
      Row(spacing: 4, children: [for (var i = 0; i < noms.length; i++) Expanded(child: Container(height: 4, decoration: ShapeDecoration(color: i <= etape ? c.brandIndigo : c.line, shape: const StadiumBorder())))]),
      Semantics(liveRegion: true, child: Text(tr('Étape {n} sur {t} · {nom}', {'n': etape + 1, 't': noms.length, 'nom': noms[etape]}), style: Textes.caption.copyWith(color: c.ink3))),
    ]);
  }
}
