import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../auditoire/auditoire.dart';
import 'campagnes.dart';
import 'campagnes_gestion.dart' show publicsCampagne;
import 'ecran_rejoindre.dart' show FicheCampagne;
import 'scanner_cp.dart';

/// Rejoindre une campagne avec le code ou le lien de l'affiche. Le code d'abord, puis ce que c'est, puis la confirmation.
class EcranCampagne extends ConsumerStatefulWidget {
  const EcranCampagne({super.key, this.code = ''});
  final String code;
  @override
  ConsumerState<EcranCampagne> createState() => _EcranCampagneState();
}

class _EcranCampagneState extends ConsumerState<EcranCampagne> {
  late final _saisie = TextEditingController(text: widget.code);
  late String _code = codeCampagne(widget.code);
  String? _erreur;
  Json? _fait;

  /// Compte créé ou ouvert à l'instant pour cette campagne : l'adhésion part toute seule.
  late final _adhesion = ref.read(liensProvider).prendreAdhesion(_code);
  @override
  void initState() {
    super.initState();
    if (_adhesion != null) WidgetsBinding.instance.addPostFrameCallback((_) => _rejoindre());
  }

  @override
  void dispose() {
    _saisie.dispose();
    super.dispose();
  }

  void _chercher() {
    final c = codeCampagne(_saisie.text);
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _erreur = c.isEmpty ? tr('Saisissez le code de l’affiche.') : null;
      if (c == _code) ref.invalidate(campagneProvider(c));
      _code = c;
    });
  }

  Future<void> _rejoindre() async {
    final u = ref.read(moiProvider);
    if (u == null) return;
    setState(() => _erreur = null);
    try {
      final d = await ref.read(apiProvider).post('/campagnes/c/${Uri.encodeComponent(_code)}/join/', {'university': u.universite, 'filiere': u.filiere, 'niveau': u.niveau, 'new_account': _adhesion?.nouveau ?? false, if ((_adhesion?.naissance ?? '').isNotEmpty) 'birth_date': _adhesion!.naissance}) as Json;
      if (!mounted) return;
      setState(() => _fait = d);
      // Une campagne peut valider l'inscription et envoyer la demande au CP.
      ref.read(sessionProvider.notifier).actualiser().ignore();
      if (u.etudiant) ref.invalidate(auditoireProvider);
    } catch (e) {
      if (mounted) setState(() => _erreur = messageErreur(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    void retour() => context.canPop() ? context.pop() : context.go(R.accueil);
    if (_fait != null) return _resultat(_fait!, retour);
    final etat = _code.isEmpty ? null : ref.watch(campagneProvider(_code)), k = etat?.value, a = k == null || k['auditoire'] == null ? null : objet(k['auditoire']);
    final role = ref.watch(moiProvider)?.role, pourMoi = k?['audience'] == role, ouverte = k?['open'] == true && pourMoi;
    return Ecran(
        ecart: 16,
        barre: Barre(tr('Rejoindre une campagne'), retour: retour),
        pied: [if (ouverte) Bouton(tr('Rejoindre'), icone: 'check', action: _rejoindre)],
        enfants: [
          TitreEcran(tr('Code de la campagne'), texte: tr('Il est écrit sous le QR code de l’affiche. Vous pouvez aussi coller le lien.')),
          if (k == null && role == 'etudiant') const BoutonScannerCp(),
          Champ(tr('Code ou lien'), controle: _saisie, icone: 'search', capitales: TextCapitalization.characters, action: TextInputAction.search, valider: _chercher, erreur: k == null ? _erreur : null),
          Bouton(tr('Rechercher'), genre: Genre.secondaire, action: _chercher),
          if (etat != null && etat.isLoading) const Squelette(hauteur: 120) else if (etat != null && etat.hasError) Alerte(messageErreur(etat.error), ton: Ton.erreur),
          if (k != null && !etat!.isLoading) ...[
            FicheCampagne(k),
            if (a != null && ouverte) Alerte(tr('Votre promotion, votre filière et votre niveau d’étude suivront ceux de votre CP. Il validera ensuite votre entrée.'), icone: 'pen'),
            if (k['open'] != true) Alerte(tr(texte(k['message'])), ton: Ton.attente) else if (!pourMoi) Alerte(tr('Cette campagne s’adresse aux comptes « {x} ».', {'x': publicsCampagne()[k['audience']] ?? ''}), ton: Ton.attente),
            if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
          ],
        ]);
  }

  Widget _resultat(Json d, VoidCallback retour) {
    final a = objet(d['auditoire']);
    final (t, ton) = switch (a['status']) {
      'member' => (tr('Vous êtes déjà membre de cet auditoire.'), Ton.ok),
      'pending' => (tr('Votre demande est envoyée à votre CP, {x}. Il doit encore l’accepter.', {'x': isole(texte(a['chef']))}), Ton.attente),
      'other' => (tr('Vous êtes déjà membre d’un autre auditoire : {x}.', {'x': isole(texte(a['name']))}), Ton.attente),
      null => ('', Ton.ok),
      _ => (texte(a['message']).isEmpty ? tr('Votre demande à l’auditoire n’a pas pu être envoyée.') : tr(texte(a['message'])), Ton.attente),
    };
    return Ecran(barre: Barre(tr('Campagne'), retour: retour), enfants: [
      EtatVide(icone: 'check', ton: Ton.ok, titre: d['already'] == true ? tr('Vous participez déjà') : tr('C’est fait'), texte: d['already'] == true ? tr('Votre participation à cette campagne était déjà enregistrée.') : tr('Votre participation à la campagne est enregistrée.')),
      if (t.isNotEmpty) Alerte(t, ton: ton),
      if (liste(a['corrections']).isNotEmpty) ...[
        TitrePartie(tr('Votre profil suit maintenant celui de votre CP'), petit: true),
        Recu([for (final x in liste(a['corrections'])) (tr(texte(x['field'])), texte(x['his']))]),
      ],
    ], pied: [
      if (a.isNotEmpty) Bouton(tr('Ouvrir mon auditoire'), action: () {
        context.pushReplacement(R.auditoire);
      }),
      Bouton(tr('Retour à l’accueil'), genre: Genre.discret, action: () => context.go(R.accueil)),
    ]);
  }
}
