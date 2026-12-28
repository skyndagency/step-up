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
import 'saisie.dart';
import 'sections.dart';

/// Inscription d'une entreprise ou d'un établissement. Une entreprise attend la validation de STEP-Up.
class EcranInscriptionOrganisation extends ConsumerStatefulWidget {
  const EcranInscriptionOrganisation({super.key});
  @override
  ConsumerState<EcranInscriptionOrganisation> createState() => _EcranInscriptionOrganisationState();
}

class _EcranInscriptionOrganisationState extends ConsumerState<EcranInscriptionOrganisation> {
  static const _connus = ['organisation', 'last_name', 'postnom', 'first_name', 'email', 'telephone', 'pays', 'ville', 'password', 'password_confirm'];
  final _s = Saisie(), _organisation = TextEditingController();
  String _role = 'entreprise', _etablissement = '';
  String? _message;
  bool _attente = false;

  bool get _ecole => _role == 'universite';

  @override
  void dispose() {
    _s.liberer();
    _organisation.dispose();
    super.dispose();
  }

  void _maj() => setState(() {});

  Future<void> _creer() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final nom = _ecole ? _etablissement.trim() : _organisation.text.trim();
    final ok = _s.retenir({..._s.controlerIdentite(), ..._s.controlerContact(avecEmail: true), ..._s.controlerMotDePasse(), if (nom.isEmpty) 'organisation': _ecole ? tr('Choisissez votre établissement.') : tr('Indiquez le nom de l’entreprise.')});
    setState(() => _message = ok ? null : tr('Corrigez les champs signalés.'));
    if (!ok) return _s.montrerErreur();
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

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    void retour() => context.canPop() ? context.pop() : context.go(R.bienvenue);
    if (_attente) {
      return Ecran(barre: Barre(tr('Inscription'), retour: retour), pied: [Bouton(tr('Terminer'), action: () => context.go(R.bienvenue))], enfants: [EtatVide(icone: 'clock', ton: Ton.attente, titre: tr('Demande envoyée'), texte: tr('STEP-Up vérifie votre entreprise. Vous pourrez vous connecter dès que votre compte est validé.'))]);
    }
    final r = ref.watch(referenceProvider).value;
    return Ecran(
        barre: Barre(tr('Entreprise ou université'), retour: retour),
        ecart: 20,
        pied: [if (_message != null) Alerte(_message!, ton: Ton.erreur), Bouton(tr('Créer le compte'), action: _creer)],
        enfants: [
          ChoixSegments(libelle: tr('Vous êtes'), options: {'entreprise': tr('Une entreprise'), 'universite': tr('Une université')}, valeur: _role, change: (v) => setState(() {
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
              if (_s.erreurs.remove('organisation') != null) _maj();
            }),
          TitrePartie(tr('Responsable du compte')),
          SectionIdentite(_s, _maj),
          SectionContact(_s, _maj, avecEmail: true),
          AutofillGroup(onDisposeAction: AutofillContextAction.cancel, child: SectionMotDePasse(_s, _maj)),
        ]);
  }
}
