import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../coordination/equipe.dart' show nomTache;
import '../inscription/saisie.dart';
import '../inscription/sections.dart';
import '../points/gestion/gestion.dart' show corpsTexte;
import 'ecran_pro.dart' show nomOrganisation;

/// Profil d'un compte Coordination, Entreprise ou Université. L'organisation se modifie depuis le compte principal.
class EcranProfilPro extends ConsumerStatefulWidget {
  const EcranProfilPro({super.key});
  @override
  ConsumerState<EcranProfilPro> createState() => _EcranProfilProState();
}

class _EcranProfilProState extends ConsumerState<EcranProfilPro> {
  static const _champs = ['last_name', 'postnom', 'first_name', 'telephone', 'pays', 'ville', 'organisation', 'adresse'];
  late final _moi = ref.read(moiProvider);
  late final Saisie _s = Saisie(_moi);
  late final _organisation = TextEditingController(text: _moi?.organisation), _adresse = TextEditingController(text: _moi?.adresse);
  String? _message;

  /// Nom de l'établissement : il relie les étudiants à leur université, il ne se change donc pas ici.
  late final bool _principal = (_moi?.pro ?? false) && _moi?.membreDe == null, _entreprise = _principal && _moi?.role == 'entreprise';

  @override
  void dispose() {
    _s.liberer();
    _organisation.dispose();
    _adresse.dispose();
    super.dispose();
  }

  void _maj() => setState(() {});

  Future<void> _enregistrer() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final ok = _s.retenir({..._s.controlerIdentite(), ..._s.controlerContact(), if (_entreprise && _organisation.text.trim().isEmpty) 'organisation': tr('Indiquez le nom de l’entreprise.')});
    setState(() => _message = null);
    if (!ok) return _s.montrerErreur();
    try {
      await ref.read(sessionProvider.notifier).modifierProfil({
        for (final e in _s.champs().entries) if (_champs.contains(e.key)) e.key: e.value,
        if (_entreprise) 'organisation': _organisation.text.trim(),
        if (_principal) 'adresse': _adresse.text.trim(),
      });
      if (mounted) dire(context, tr('Profil enregistré'));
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
    final u = ref.watch(moiProvider);
    if (u == null) return const Scaffold();
    return Ecran(
        ecart: 20,
        barre: Barre(tr('Mon profil'), retour: () => context.canPop() ? context.pop() : context.go(R.accueil)),
        pied: [if (_message != null) Alerte(_message!, ton: Ton.erreur), Bouton(tr('Enregistrer'), action: _enregistrer)],
        enfants: [
          if (_entreprise) Champ(tr('Nom de l’entreprise'), key: _s.cle('organisation'), controle: _organisation, max: 160, erreur: _s.erreurs['organisation'], capitales: TextCapitalization.words) else if (u.pro) Recu([(u.role == 'universite' ? tr('Établissement') : tr('Entreprise'), nomOrganisation(u)), if (u.fonction.isNotEmpty) (tr('Fonction'), u.fonction)]),
          if (_principal) Champ(tr('Adresse'), key: _s.cle('adresse'), controle: _adresse, facultatif: true, max: 200, erreur: _s.erreurs['adresse'], capitales: TextCapitalization.sentences, indice: tr('Avenue, numéro, commune, ville')),
          SectionIdentite(_s, _maj),
          SectionContact(_s, _maj),
          if (u.membreDe != null && u.taches.isNotEmpty) Bloc(ecart: 4, enfants: [TitrePartie(tr('Mes tâches'), petit: true), for (final t in u.taches) if (u.peut(t)) corpsTexte(context, '• ${nomTache(t)}')]),
          TitrePartie(tr('Connexion')),
          Recu([(tr('E-mail'), sens(u.email))]),
          Rangee(icone: 'lock', titre: u.aUnMotDePasse ? tr('Changer le mot de passe') : tr('Définir un mot de passe'), action: () => context.push(R.changerMotDePasse)),
        ]);
  }
}
