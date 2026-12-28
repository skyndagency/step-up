import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/modeles.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../parcours/ecran_suppression.dart';
import 'saisie.dart';
import 'sections.dart';

/// Fin d'inscription d'une entreprise, d'une université ou de la Coordination dont le compte est incomplet.
class EcranCompleterPro extends ConsumerStatefulWidget {
  const EcranCompleterPro({super.key});
  @override
  ConsumerState<EcranCompleterPro> createState() => _EcranCompleterProState();
}

class _EcranCompleterProState extends ConsumerState<EcranCompleterPro> {
  static const _champs = ['last_name', 'postnom', 'first_name', 'telephone', 'pays', 'ville', 'organisation', 'adresse', 'accept_terms'];
  late final Utilisateur? _moi = ref.read(moiProvider);
  late final _s = Saisie(_moi);
  late final _organisation = TextEditingController(text: _moi?.organisation), _adresse = TextEditingController(text: _moi?.adresse);
  late final bool _entreprise = _moi?.role == 'entreprise';
  String? _message;

  @override
  void dispose() {
    _s.liberer();
    _organisation.dispose();
    _adresse.dispose();
    super.dispose();
  }

  void _maj() => setState(() {});

  Future<void> _envoyer() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final ok = _s.retenir({
      ..._s.controlerIdentite(),
      ..._s.controlerContact(),
      if (_entreprise && _organisation.text.trim().isEmpty) 'organisation': tr('Indiquez le nom de l’entreprise.'),
      if (_entreprise && _adresse.text.trim().length < 8) 'adresse': tr('Indiquez l’adresse du siège (avenue, numéro, commune).'),
      ..._s.controlerConditions(),
    });
    setState(() => _message = null);
    if (!ok) return _s.montrerErreur();
    try {
      await ref.read(sessionProvider.notifier).completer({
        for (final e in _s.champs().entries) if (_champs.contains(e.key)) e.key: e.value,
        if (_entreprise) ...{'organisation': _organisation.text.trim(), 'adresse': _adresse.text.trim()},
        'accept_terms': true,
      });
    } on ErreurApi catch (e) {
      if (!mounted) return;
      final m = _s.recevoir(e, _champs);
      setState(() => _message = m);
      _s.montrerErreur();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    return Ecran(
        ecart: 20,
        barre: Barre(tr('Terminer l’inscription')),
        pied: [
          if (_message != null) Alerte(_message!, ton: Ton.erreur),
          Bouton(tr('Terminer mon inscription'), action: _envoyer),
          Bouton(tr('Se déconnecter'), genre: Genre.discret, action: () => ref.read(sessionProvider.notifier).deconnecter()),
        ],
        enfants: [
          TitreEcran(tr('Complétez votre inscription'), texte: tr('Quelques informations manquent encore pour ouvrir votre espace.')),
          if (_entreprise) ...[
            Champ(tr('Nom de l’entreprise'), key: _s.cle('organisation'), controle: _organisation, max: 160, erreur: _s.erreurs['organisation'], capitales: TextCapitalization.words),
            Champ(tr('Adresse du siège'), key: _s.cle('adresse'), controle: _adresse, max: 200, erreur: _s.erreurs['adresse'], capitales: TextCapitalization.sentences, indice: tr('Avenue, numéro, commune, ville')),
          ],
          SectionIdentite(_s, _maj),
          SectionContact(_s, _maj),
          SectionConditions(_s, _maj),
          Lien(tr('Supprimer mon compte'), action: () => ouvrirSuppression(Navigator.of(context))),
        ]);
  }
}
