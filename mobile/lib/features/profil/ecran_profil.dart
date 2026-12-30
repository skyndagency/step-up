import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/envoi.dart';
import '../../core/lecture.dart';
import '../../core/langue.dart';
import '../../core/modeles.dart';
import '../../core/reference.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../inscription/saisie.dart';
import '../inscription/sections.dart';
import 'photo_profil.dart';

const _champs = {'last_name', 'postnom', 'first_name', 'telephone', 'pays', 'ville'};

/// Profil de l'étudiant : nom, téléphone et adresse. Les études suivent l'auditoire et se lisent seulement.
class EcranProfil extends ConsumerStatefulWidget {
  const EcranProfil({super.key});
  @override
  ConsumerState<EcranProfil> createState() => _EcranProfilState();
}

class _EcranProfilState extends ConsumerState<EcranProfil> {
  late final Saisie _s = Saisie(ref.read(moiProvider)); // rempli une seule fois : la session change pendant l'envoi
  String? _message;

  @override
  void dispose() {
    _s.liberer();
    super.dispose();
  }

  void _maj() => setState(() {});

  Future<void> _enregistrer() async {
    final ok = _s.retenir({..._s.controlerIdentite(), ..._s.controlerContact()});
    setState(() => _message = null);
    if (!ok) return _s.montrerErreur();
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      await ref.read(sessionProvider.notifier).modifierProfil({for (final e in _s.champs().entries) if (_champs.contains(e.key)) e.key: e.value});
      if (mounted) dire(context, tr('Profil enregistré'));
    } on ErreurApi catch (e) {
      if (!mounted) return;
      final message = _s.recevoir(e, _champs);
      setState(() => _message = message);
      _s.montrerErreur();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider) ?? const Utilisateur(id: 0), r = ref.watch(referenceProvider).value;
    String ou(String v) => v.isEmpty ? '—' : isole(v);
    return Ecran(
      ecart: 20,
      marge: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      barre: Barre(tr('Mon profil'), retour: () => context.canPop() ? context.pop() : context.go(R.accueil)),
      pied: [if (_message != null) Alerte(_message!, ton: Ton.erreur), Bouton(tr('Enregistrer'), action: _enregistrer)],
      enfants: [
        const MaPhoto(),
        SectionIdentite(_s, _maj),
        SectionContact(_s, _maj),
        TitrePartie(tr('Mes études')),
        Recu([
          (tr('Université ou institut'), ou(u.universite)),
          (tr('Filière'), ou(u.filiere)),
          (tr('Niveau'), ou(r?.nomNiveau(u.niveau) ?? u.niveau)),
        ]),
        Text(tr('Ces informations suivent celles de votre auditoire, tenues par votre CP.'), style: Textes.caption.copyWith(color: context.c.ink3)),
        TitrePartie(tr('Connexion')),
        Recu([(tr('E-mail'), sens(u.email))]),
        Rangee(icone: 'lock', titre: u.aUnMotDePasse ? tr('Changer le mot de passe') : tr('Définir un mot de passe'), action: () => context.push(R.changerMotDePasse)),
      ],
    );
  }
}

/// Change le mot de passe, ou en définit un pour un compte créé avec Google.
class EcranChangerMotDePasse extends ConsumerStatefulWidget {
  const EcranChangerMotDePasse({super.key});
  @override
  ConsumerState<EcranChangerMotDePasse> createState() => _EcranChangerMotDePasseState();
}

class _EcranChangerMotDePasseState extends ConsumerState<EcranChangerMotDePasse> {
  final _ancien = TextEditingController(), _nouveau = TextEditingController(), _encore = TextEditingController();
  late final bool _avecAncien = ref.read(moiProvider)?.aUnMotDePasse ?? true;
  var _erreurs = <String, String>{};
  String? _message;

  @override
  void dispose() {
    for (final c in [_ancien, _nouveau, _encore]) {
      c
        ..clear()
        ..dispose();
    }
    super.dispose();
  }

  void _efface(String champ) => setState(() => _erreurs.remove(champ));

  Future<void> _enregistrer() async {
    final (a, b, c) = reglesMotDePasse(_nouveau.text);
    setState(() {
      _message = null;
      _erreurs = {
        if (_avecAncien && _ancien.text.isEmpty) 'old_password': tr('Saisissez votre mot de passe actuel.'),
        if (!(a && b && c)) 'new_password': tr('Mot de passe : 8 caractères minimum, avec une lettre et un chiffre.'),
        if (_nouveau.text != _encore.text) 'new_password_confirm': tr('Les mots de passe ne correspondent pas.'),
      };
    });
    if (_erreurs.isNotEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      await ref.read(sessionProvider.notifier).changerMotDePasse({if (_avecAncien) 'old_password': _ancien.text, 'new_password': _nouveau.text, 'new_password_confirm': _encore.text});
      if (!mounted) return;
      dire(context, _avecAncien ? tr('Mot de passe modifié') : tr('Mot de passe défini'));
      _retour();
    } on ErreurApi catch (e) {
      if (!mounted) return;
      final connus = {for (final x in e.champs.entries) if (const {'old_password', 'new_password', 'new_password_confirm'}.contains(x.key)) x.key: tr(x.value)};
      setState(() {
        _erreurs = connus;
        // Réponse perdue : le changement a pu passer. L'ancien ou le nouveau mot de passe fonctionne.
        _message = connus.isNotEmpty ? null : incertain(e) ? '${tr(e.message)}\n${tr('Le changement est peut-être passé : essayez d’abord le nouveau mot de passe à la prochaine connexion.')}' : tr(e.message);
      });
    }
  }

  void _retour() => context.canPop() ? context.pop() : context.go(R.profil);

  @override
  Widget build(BuildContext context) => Ecran(
        ecart: 16,
        marge: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        barre: Barre(_avecAncien ? tr('Changer le mot de passe') : tr('Définir un mot de passe'), retour: _retour),
        pied: [if (_message != null) Alerte(_message!, ton: Ton.erreur), Bouton(tr('Enregistrer'), action: _enregistrer)],
        enfants: [
          if (_avecAncien)
            Champ(tr('Mot de passe actuel'), controle: _ancien, secret: true, erreur: _erreurs['old_password'], remplissage: const [AutofillHints.password], change: (_) => _efface('old_password'))
          else
            Text(tr('Compte Google : définissez un mot de passe pour pouvoir aussi vous connecter par e-mail.'), style: context.corps.copyWith(color: context.c.ink2)),
          Champ(tr('Nouveau mot de passe'), controle: _nouveau, secret: true, erreur: _erreurs['new_password'], remplissage: const [AutofillHints.newPassword], change: (_) => _efface('new_password')),
          ReglesMotDePasse(_nouveau.text),
          Champ(tr('Confirmer le mot de passe'), controle: _encore, secret: true, erreur: _erreurs['new_password_confirm'], remplissage: const [AutofillHints.newPassword], action: TextInputAction.done, change: (_) => _efface('new_password_confirm')),
        ],
      );
}
