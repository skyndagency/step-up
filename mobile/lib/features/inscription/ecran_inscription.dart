import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reference.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../campagnes/ecran_rejoindre.dart';
import '../entree/google.dart';
import 'parrain.dart';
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
  const EcranInscription({super.key, this.campagne});

  /// Campagne à rejoindre avec ce nouveau compte (`GET /campagnes/c/<code>/`).
  final Json? campagne;
  @override
  ConsumerState<EcranInscription> createState() => _EcranInscriptionState();
}

class _EcranInscriptionState extends ConsumerState<EcranInscription> {
  final _s = Saisie(), _invitation = TextEditingController();
  late final Json? _campagne = widget.campagne, _auditoire = _campagne?['auditoire'] == null ? null : objet(_campagne!['auditoire']);
  String _naissance = '', _parrain = '';
  int _etape = 0;
  bool _envoi = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    // Campagne d'un CP : les études sont celles de son auditoire.
    if (_auditoire case final a?) {
      _s
        ..universite = texte(a['university'])
        ..filiere = texte(a['filiere'])
        ..vacation = texte(a['vacation'])
        ..niveau = const {'g0': 'bac', 'l1': 'bac2', 'l2': 'bac2', 'l3': 'bac3', 'm1': 'bac4', 'm2': 'bac5', 'doc': 'doc'}[a['promotion']] ?? 'bac2';
    }
  }

  @override
  void dispose() {
    _invitation.dispose();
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

  /// Vrai si la saisie peut continuer : pas de code, code valable, ou réseau absent (le code est gardé).
  Future<bool> _lireInvitation() async {
    final code = codeParrain(_invitation.text);
    _parrain = '';
    if (code.isNotEmpty) {
      try {
        final p = await lireParrain(ref.read(apiProvider), code);
        if (p == null) {
          if (mounted) setState(() => _s.erreurs['invitation'] = tr('Ce code d’invitation n’est plus valable. Corrigez-le ou effacez-le.'));
          return false;
        }
        _parrain = p;
      } on ErreurApi {
        // Vérifié à la fin de l'inscription.
      }
    }
    await garderParrain(code);
    return mounted;
  }

  Future<void> _continuer() async {
    if (_etape == 0 && _campagne == null && _s.controlerIdentite().isEmpty && !await _lireInvitation()) return;
    final ok = _s.retenir(switch (_etape) { 0 => {..._s.controlerIdentite(), if (_campagne != null && _naissance.isEmpty) 'birth_date': tr('Indiquez votre date de naissance.')}, 1 => _s.controlerContact(avecEmail: true), _ => _s.controlerEtudes() });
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
    final k = _campagne, liens = ref.read(liensProvider);
    try {
      if (k != null) {
        final suite = await chercherMembre(context, ref, code: texte(k['code']), motDePasse: _s.mdp.text, naissance: _naissance, reponses: {'prenom': _s.prenom.text.trim(), 'nom': _s.nom.text.trim(), 'postnom': _s.postnom.text.trim(), 'email': _s.email.text.trim(), 'tel': _s.numero, 'birth_date': _naissance, 'university': _s.universite.trim()});
        if (!mounted || suite == Reconnu.arret) return;
        if (suite == Reconnu.adressePrise) {
          _aller(1);
          setState(() => _s.erreurs['email'] = tr('Cette adresse e-mail appartient déjà à un compte STEP-Up : indiquez votre propre adresse.'));
          return;
        }
        liens.adherer(texte(k['code']), nouveau: true, naissance: _naissance);
      }
      await ref.read(sessionProvider.notifier).inscrire({..._s.champs(), 'email': _s.email.text.trim(), 'password': _s.mdp.text, 'password_confirm': _s.mdp2.text});
      // La suite est automatique : le routeur ouvre l'accueil.
      TextInput.finishAutofillContext();
    } on ErreurApi catch (e) {
      liens.oublier();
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
    final derniere = _etape == 3, k = _campagne, a = _auditoire, an = DateTime.now().year;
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
            if (k != null && _etape == 0) Alerte(tr('Campagne : {x}', {'x': isole(texte(k['name']))})),
            if (_message != null) Alerte(_message!, ton: Ton.erreur),
            ...switch (_etape) {
              0 => [TitreEcran(tr('Qui êtes-vous ?'), texte: tr('Écrivez vos noms comme sur votre carte d’étudiant.')), if (k == null) BoutonGoogle(erreur: (m) => setState(() => _message = m)), SectionIdentite(_s, _maj),
                if (k != null)
                  ChampDate(tr('Date de naissance'), key: _s.cle('birth_date'), valeur: _naissance, parAnnee: true, min: DateTime(an - 70), max: DateTime(an - 15, 12, 31), initiale: DateTime(an - 20), erreur: _s.erreurs['birth_date'], change: (v) => setState(() {
                        _naissance = v;
                        _s.erreurs.remove('birth_date');
                      }))
                else
                  Champ(tr('Code d’invitation'), key: _s.cle('invitation'), controle: _invitation, facultatif: true, capitales: TextCapitalization.characters, erreur: _s.erreurs['invitation'], aide: tr('Si un étudiant vous a invité : son code, ou le lien reçu.'), change: (_) {
                    if (_s.erreurs.remove('invitation') != null) _maj();
                  }),
              ],
              1 => [TitreEcran(tr('Comment vous joindre ?')), if (_parrain.isNotEmpty) Alerte(tr('{x} vous invite sur STEP-Up.', {'x': isole(_parrain)}), ton: Ton.ok), SectionContact(_s, _maj, avecEmail: true)],
              2 when a != null => [
                TitreEcran(tr('Vos études'), texte: tr('Elles viennent de la campagne de votre CP. Il validera ensuite votre entrée.')),
                Recu([(tr('Université ou institut'), _s.universite), (tr('Promotion'), texte(a['promotion_label'])), (tr('Filière'), _s.filiere), if (texte(a['vacation_label']).isNotEmpty) (tr('Vacation'), tr(texte(a['vacation_label']))), if (texte(a['chef']).isNotEmpty) (tr('CP'), isole(texte(a['chef'])))]),
              ],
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
