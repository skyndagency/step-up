import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reference.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../campagnes/ecran_rejoindre.dart';
import 'saisie.dart';
import 'sections.dart';

/// Inscription d'une entreprise ou d'un établissement. Une entreprise attend la validation de STEP-Up.
class EcranInscriptionOrganisation extends ConsumerStatefulWidget {
  const EcranInscriptionOrganisation({super.key, this.campagne});

  /// Campagne à rejoindre (`GET /campagnes/c/<code>/`) : elle fixe le rôle et permet de rejoindre l'équipe d'une organisation déjà inscrite.
  final Json? campagne;
  @override
  ConsumerState<EcranInscriptionOrganisation> createState() => _EcranInscriptionOrganisationState();
}

class _EcranInscriptionOrganisationState extends ConsumerState<EcranInscriptionOrganisation> {
  static const _connus = ['organisation', 'last_name', 'postnom', 'first_name', 'email', 'telephone', 'pays', 'ville', 'password', 'password_confirm'];
  final _s = Saisie(), _organisation = TextEditingController(), _fonction = TextEditingController(), _adresse = TextEditingController();
  late final Json? _campagne = widget.campagne;
  late String _role = _campagne == null ? 'entreprise' : texte(_campagne['audience']);
  String _etablissement = '', _equipe = '';

  /// Entreprises déjà inscrites dont le nom ressemble à la saisie.
  List<String> _connues = const [];
  Timer? _pause;
  String? _message;
  bool _attente = false, _nouvelle = false;

  bool get _ecole => _role == 'universite';

  static List<String> _fonctions(String role) => role == 'universite' ? const ['Chef du Département des stages', 'Secrétariat académique', 'Doyen / Vice-doyen', 'Appariteur'] : const ['Maître de stage', 'Responsable RH', 'Contact des stages', 'Direction générale'];
  bool get _dejaInscrite => _connues.any((x) => normaliser(x) == normaliser(_organisation.text.trim()));

  void _suggerer() {
    _pause?.cancel();
    final k = _campagne, q = _organisation.text.trim();
    if (k == null || _ecole) return;
    _pause = Timer(const Duration(milliseconds: 350), () async {
      try {
        final d = q.length < 2 ? const <String, dynamic>{} : objet(await ref.read(apiProvider).get('/campagnes/c/${texte(k['code'])}/orgs/?q=${Uri.encodeQueryComponent(q)}'));
        if (mounted && q == _organisation.text.trim()) setState(() => _connues = [for (final x in d['results'] as List? ?? const []) '$x']);
      } on ErreurApi {
        // Sans suggestion : le serveur reconnaît l'entreprise à la création.
      }
    });
  }

  @override
  void dispose() {
    _pause?.cancel();
    _fonction.dispose();
    _adresse.dispose();
    _s.liberer();
    _organisation.dispose();
    super.dispose();
  }

  void _maj() => setState(() {});

  Future<void> _creer() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final k = _campagne, nom = _ecole ? _etablissement.trim() : _organisation.text.trim();
    final ok = _s.retenir({..._s.controlerIdentite(), ..._s.controlerContact(avecEmail: true), ..._s.controlerMotDePasse(), if (nom.isEmpty) 'organisation': _ecole ? tr('Choisissez votre établissement.') : tr('Indiquez le nom de l’entreprise.'), if (k != null && _fonction.text.trim().isEmpty) 'fonction': tr('Indiquez votre fonction.'), if (k != null && !_ecole && !_dejaInscrite && _adresse.text.trim().length < 8) 'adresse': tr('Indiquez l’adresse du siège (avenue, numéro, commune).')});
    setState(() => _message = ok ? null : tr('Corrigez les champs signalés.'));
    if (!ok) return _s.montrerErreur();
    if (k != null) return _rejoindre(k, nom);
    try {
      final attente = await ref.read(sessionProvider.notifier).inscrireOrganisation({
        'role': _role, 'organisation': nom, if (_ecole) 'universite': nom, 'first_name': _s.prenom.text.trim(), 'last_name': _s.nom.text.trim(), 'postnom': _s.postnom.text.trim(),
        'email': _s.email.text.trim(), 'telephone': _s.numero, 'pays': _s.pays, 'ville': _s.ville.trim(), 'password': _s.mdp.text, 'password_confirm': _s.mdp2.text,
      });
      TextInput.finishAutofillContext();
      _s.effacerMotDePasse();
      if (mounted && attente) setState(() => _attente = true);
    } on ErreurApi catch (e) {
      if (!mounted) return;
      final m = _s.recevoir(e, _connus);
      setState(() => _message = m);
      _s.montrerErreur();
    }
  }

  Future<void> _rejoindre(Json k, String nom) async {
    final code = texte(k['code']), liens = ref.read(liensProvider), mdp = _s.mdp.text, email = _s.email.text.trim(), prenom = _s.prenom.text.trim(), famille = [_s.nom.text.trim(), _s.postnom.text.trim()].where((x) => x.isNotEmpty).join(' ');
    try {
      final suite = await chercherMembre(context, ref, code: code, motDePasse: mdp, reponses: {'prenom': prenom, 'nom': famille, 'email': email, 'tel': _s.numero, 'organisation': nom});
      if (!mounted || suite == Reconnu.arret) return;
      if (suite == Reconnu.adressePrise) {
        setState(() => _s.erreurs['email'] = tr('Cette adresse e-mail appartient déjà à un compte STEP-Up : indiquez votre propre adresse.'));
        return _s.montrerErreur();
      }
      final d = objet(await ref.read(apiProvider).post('/campagnes/c/$code/org-signup/', {'organisation': nom, 'prenom': prenom, 'nom': famille, 'fonction': _fonction.text.trim(), 'email': email, 'tel': _s.numero, 'password': mdp, 'adresse': _adresse.text.trim(), 'ville': _s.ville.trim(), 'pays': _s.pays}));
      TextInput.finishAutofillContext();
      if (d['pending'] == true) {
        _s.effacerMotDePasse();
        if (mounted) {
          setState(() {
            _equipe = texte(d['organisation']);
            _nouvelle = d['nouveau'] == true;
            _attente = true;
          });
        }
        return;
      }
      liens.adherer(code, nouveau: true);
      await ref.read(sessionProvider.notifier).connecter(email, mdp);
    } on ErreurApi catch (e) {
      liens.oublier();
      if (mounted) setState(() => _message = messageErreur(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    void retour() => context.canPop() ? context.pop() : context.go(R.bienvenue);
    if (_attente) {
      return Ecran(barre: Barre(tr('Inscription'), retour: retour), pied: [Bouton(tr('Terminer'), action: () => context.go(R.bienvenue))], enfants: [EtatVide(icone: 'clock', ton: Ton.attente, titre: tr('Demande envoyée'), texte: _equipe.isEmpty ? tr('STEP-Up vérifie votre entreprise. Vous pourrez vous connecter dès que votre compte est validé.') : _nouvelle ? tr('STEP-Up vérifie votre demande pour « {x} » avant d’ouvrir son espace.', {'x': isole(_equipe)}) : tr('Vous rejoindrez l’équipe de {x} dès que l’administration aura validé votre compte.', {'x': isole(_equipe)}))]);
    }
    final r = ref.watch(referenceProvider).value, k = _campagne;
    return Ecran(
        barre: Barre(tr('Entreprise ou université'), retour: retour),
        ecart: 20,
        pied: [if (_message != null) Alerte(_message!, ton: Ton.erreur), Bouton(tr('Créer le compte'), action: _creer)],
        enfants: [
          if (k != null) Alerte(tr('Campagne : {x}', {'x': isole(texte(k['name']))})) else ChoixSegments(libelle: tr('Vous êtes'), options: {'entreprise': tr('Une entreprise'), 'universite': tr('Une université')}, valeur: _role, change: (v) => setState(() {
                _role = v;
                _s.erreurs.remove('organisation');
              })),
          if (_ecole)
            ChampListe(tr('Université ou institut'), key: _s.cle('organisation'), valeur: _etablissement, choix: r?.universites ?? const [], libre: true, recherche: tr('Rechercher par nom ou par sigle'), indice: tr('Rechercher'), erreur: _s.erreurs['organisation'], change: (x) => setState(() {
                  _etablissement = x.valeur;
                  _s.erreurs.remove('organisation');
                }))
          else
            Champ(tr('Nom de l’entreprise'), key: _s.cle('organisation'), controle: _organisation, max: 160, erreur: _s.erreurs['organisation'], capitales: TextCapitalization.words, change: (_) {
              _suggerer();
              if (_s.erreurs.remove('organisation') != null) _maj();
            }),
          if (k != null && _dejaInscrite)
            Alerte(tr('Cette entreprise est déjà sur STEP-Up : vous rejoindrez son équipe après validation.'))
          else if (k != null)
            for (final x in _connues) Rangee(icone: 'users', titre: x, detail: tr('Déjà sur STEP-Up · rejoindre son équipe'), action: () => setState(() => _organisation.text = x)),
          if (k != null && !_ecole && !_dejaInscrite) Champ(tr('Adresse du siège'), key: _s.cle('adresse'), controle: _adresse, max: 200, erreur: _s.erreurs['adresse'], capitales: TextCapitalization.sentences, indice: tr('Avenue, numéro, commune, ville')),
          if (k != null) ...[
            ChoixSegments(libelle: tr('Votre fonction'), options: {for (final f in _fonctions(_role)) f: tr(f)}, valeur: _fonction.text, change: (v) => setState(() {
                  _fonction.text = v;
                  _s.erreurs.remove('fonction');
                })),
            Champ(tr('Ou précisez votre fonction'), key: _s.cle('fonction'), controle: _fonction, max: 120, erreur: _s.erreurs['fonction'], capitales: TextCapitalization.sentences, change: (_) => setState(() => _s.erreurs.remove('fonction'))),
          ],
          TitrePartie(tr('Responsable du compte')),
          SectionIdentite(_s, _maj),
          SectionContact(_s, _maj, avecEmail: true),
          AutofillGroup(onDisposeAction: AutofillContextAction.cancel, child: SectionMotDePasse(_s, _maj)),
        ]);
  }
}
