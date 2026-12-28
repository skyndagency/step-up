import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/theme.dart';
import '../auditoire/auditoire.dart';
import 'campagnes.dart';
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
      final d = await ref.read(apiProvider).post('/campagnes/c/${Uri.encodeComponent(_code)}/join/', {'university': u.universite, 'filiere': u.filiere, 'niveau': u.niveau, 'new_account': false}) as Json;
      if (!mounted) return;
      setState(() => _fait = d);
      // Une campagne peut valider l'inscription et envoyer la demande au CP.
      ref.read(sessionProvider.notifier).actualiser().ignore();
      ref.invalidate(auditoireProvider);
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
    final ouverte = k?['open'] == true && k?['audience'] == 'etudiant';
    return Ecran(
        ecart: 16,
        barre: Barre(tr('Rejoindre une campagne'), retour: retour),
        pied: [if (ouverte) Bouton(tr('Rejoindre'), icone: 'check', action: _rejoindre)],
        enfants: [
          TitreEcran(tr('Code de la campagne'), texte: tr('Il est écrit sous le QR code de l’affiche. Vous pouvez aussi coller le lien.')),
          if (k == null) const BoutonScannerCp(),
          Champ(tr('Code ou lien'), controle: _saisie, icone: 'search', capitales: TextCapitalization.characters, action: TextInputAction.search, valider: _chercher, erreur: k == null ? _erreur : null),
          Bouton(tr('Rechercher'), genre: Genre.secondaire, action: _chercher),
          if (etat != null && etat.isLoading) const Squelette(hauteur: 120) else if (etat != null && etat.hasError) Alerte(messageErreur(etat.error), ton: Ton.erreur),
          if (k != null && !etat!.isLoading) ...[
            Bloc(accent: true, enfants: [
              TitrePartie(texte(k['name'])),
              if (texte(k['description']).isNotEmpty) Text(texte(k['description']), style: context.corps.copyWith(color: context.c.ink2)),
              if (a != null) Text(tr('Auditoire : {x}', {'x': isole(texte(a['name']))}), style: context.corps.copyWith(color: context.c.ink2)),
              if (a != null && texte(a['chef']).isNotEmpty) Text(tr('CP : {x}', {'x': isole(texte(a['chef']))}), style: context.corps.copyWith(color: context.c.ink2)),
              if (texte(k['ends_at']).isNotEmpty) Text(tr('Jusqu’au {x}', {'x': moment(k['ends_at'])}), style: context.corps.copyWith(color: context.c.ink3)),
            ]),
            if (a != null && ouverte) Alerte(tr('Votre promotion, votre filière et votre niveau d’étude suivront ceux de votre CP. Il validera ensuite votre entrée.'), icone: 'pen'),
            if (k['open'] != true) Alerte(tr(texte(k['message'])), ton: Ton.attente) else if (k['audience'] != 'etudiant') Alerte(tr('Cette campagne ne s’adresse pas aux étudiants.'), ton: Ton.attente),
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
