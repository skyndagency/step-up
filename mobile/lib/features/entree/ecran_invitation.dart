import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/envoi.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../coordination/equipe.dart' show nomTache;
import '../inscription/saisie.dart' show reglesMotDePasse;
import '../inscription/sections.dart' show ReglesMotDePasse;
import '../points/gestion/gestion.dart' show corpsTexte;

/// Jeton d'un lien d'invitation, ou du code seul.
String jetonDe(String t) {
  final s = t.trim(), m = RegExp(r'(?:[?&]t=|/i/)([A-Za-z0-9_-]+)').firstMatch(s);
  return m?.group(1) ?? (RegExp(r'^[A-Za-z0-9_-]{16,}$').hasMatch(s) ? s : '');
}

/// Rejoindre une équipe : lire l'invitation, choisir son mot de passe, entrer.
class EcranInvitation extends ConsumerStatefulWidget {
  const EcranInvitation({super.key, this.jeton = ''});
  final String jeton;
  @override
  ConsumerState<EcranInvitation> createState() => _EcranInvitationState();
}

class _EcranInvitationState extends ConsumerState<EcranInvitation> {
  final _lien = TextEditingController(), _mdp = TextEditingController(), _mdp2 = TextEditingController();
  late String _jeton = widget.jeton;
  Json? _i;
  bool _lecture = false;
  String? _erreur;
  Map<String, String> _fautes = const {};

  @override
  void initState() {
    super.initState();
    if (_jeton.isNotEmpty) _lire();
  }

  @override
  void dispose() {
    for (final t in [_lien, _mdp, _mdp2]) {
      t
        ..clear()
        ..dispose();
    }
    super.dispose();
  }

  Future<void> _lire() async {
    setState(() {
      _lecture = true;
      _erreur = null;
    });
    Json? i;
    String? erreur;
    try {
      i = objet(await ref.read(apiProvider).get('/auth/invitation/$_jeton/'));
    } on ErreurApi catch (e) {
      erreur = messageErreur(e);
    }
    if (!mounted) return;
    setState(() {
      _lecture = false;
      _i = i;
      _erreur = erreur;
    });
  }

  Future<void> _chercher() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final j = jetonDe(_lien.text);
    if (j.isEmpty) return setState(() => _erreur = tr('Collez le lien complet reçu dans l’invitation.'));
    _jeton = j;
    await _lire();
  }

  Future<void> _coller() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    if (mounted && (d?.text ?? '').isNotEmpty) setState(() => _lien.text = d!.text!.trim());
  }

  Future<void> _accepter() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final (a, b, c) = reglesMotDePasse(_mdp.text);
    setState(() {
      _erreur = null;
      _fautes = {
        if (!(a && b && c)) 'password': tr('Mot de passe : 8 caractères minimum, avec une lettre et un chiffre.'),
        if (_mdp.text != _mdp2.text) 'password_confirm': tr('Les mots de passe ne correspondent pas.'),
      };
    });
    if (_fautes.isNotEmpty) return;
    try {
      await ref.read(sessionProvider.notifier).accepterInvitation(_jeton, _mdp.text);
      TextInput.finishAutofillContext();
    } on ErreurApi catch (e) {
      if (!mounted) return;
      setState(() {
        _fautes = {for (final x in e.champs.entries) x.key: tr(x.value)};
        _erreur = _fautes.isEmpty ? messageEnvoi(e) : null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final i = _i;
    return Ecran(
        barre: Barre(tr('Invitation'), retour: () => context.canPop() ? context.pop() : context.go(R.bienvenue)),
        ecart: 16,
        pied: [
          if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
          if (i != null) Bouton(tr('Rejoindre l’équipe'), icone: 'check', action: _accepter) else if (!_lecture) Bouton(tr('Continuer'), action: _chercher),
        ],
        enfants: [
          if (_lecture)
            const Squelette(hauteur: 200)
          else if (i == null) ...[
            TitreEcran(tr('Rejoindre une équipe'), texte: tr('Collez ici le lien reçu par e-mail ou par message.')),
            Champ(tr('Lien d’invitation'), controle: _lien, clavier: TextInputType.url, lignes: 2),
            Bouton(tr('Coller'), genre: Genre.secondaire, action: _coller),
          ] else ...[
            TitreEcran(tr('Bonjour {x}.', {'x': texte(i['first_name'])}), texte: tr('{a} vous invite à rejoindre {b}.', {'a': isole(texte(i['invited_by'])), 'b': isole(texte(i['organisation']))})),
            Recu([(tr('Fonction'), texte(i['fonction'])), (tr('E-mail de connexion'), sens(texte(i['email'])))]),
            Bloc(ecart: 4, enfants: [TitrePartie(tr('Ce que vous pourrez faire'), petit: true), for (final t in i['tasks'] as List? ?? const []) corpsTexte(context, '• ${nomTache('$t')}')]),
            AutofillGroup(
                onDisposeAction: AutofillContextAction.cancel,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
                  Champ(tr('Choisissez un mot de passe'), controle: _mdp, secret: true, erreur: _fautes['password'], remplissage: const [AutofillHints.newPassword], change: (_) => setState(() {})),
                  ReglesMotDePasse(_mdp.text),
                  Champ(tr('Confirmer le mot de passe'), controle: _mdp2, secret: true, erreur: _fautes['password_confirm'], remplissage: const [AutofillHints.newPassword], action: TextInputAction.done),
                ])),
          ],
        ]);
  }
}
