import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/modeles.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../parcours/ecran_suppression.dart';
import 'saisie.dart';
import 'sections.dart';

const _champs = ['last_name', 'postnom', 'first_name', 'telephone', 'pays', 'ville', 'universite', 'niveau', 'filiere', 'vacation', 'accept_terms'];

/// Fin d'inscription d'un compte Google ou, avec [correction], profil à corriger après un refus de la Coordination.
class EcranCompleter extends ConsumerStatefulWidget {
  const EcranCompleter({super.key, this.correction = false});
  final bool correction;
  @override
  ConsumerState<EcranCompleter> createState() => _EcranCompleterState();
}

class _EcranCompleterState extends ConsumerState<EcranCompleter> {
  late final Utilisateur? _moi;
  late final Saisie _s;
  String? _message;

  @override
  void initState() {
    super.initState();
    _moi = ref.read(moiProvider); // rempli une seule fois : la session change pendant l'envoi
    _s = Saisie(_moi);
  }

  @override
  void dispose() {
    _s.liberer();
    super.dispose();
  }

  void _maj() => setState(() {});

  Future<void> _envoyer() async {
    final corr = widget.correction;
    final ok = _s.retenir({..._s.controlerIdentite(), ..._s.controlerContact(), ..._s.controlerEtudes(avecVacation: !corr), if (!corr) ..._s.controlerConditions()});
    setState(() => _message = null);
    if (!ok) return _s.montrerErreur();
    FocusManager.instance.primaryFocus?.unfocus();
    final session = ref.read(sessionProvider.notifier);
    try {
      if (corr) {
        await session.corriger(_s.champs(avecVacation: false));
        if (mounted) context.go(R.accueil);
      } else {
        await session.completer({..._s.champs(), 'accept_terms': true}); // puis le routeur ouvre l'accueil
      }
    } on ErreurApi catch (e) {
      if (!mounted) return;
      final message = _s.recevoir(e, _champs);
      setState(() => _message = message);
      _s.montrerErreur();
    }
  }

  @override
  Widget build(BuildContext context) {
    final corr = widget.correction, motif = _moi?.inscriptionNote ?? '';
    return Ecran(
      ecart: 20,
      marge: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      barre: corr ? Barre(tr('Corriger mon profil'), retour: () => context.canPop() ? context.pop() : context.go(R.accueil)) : Barre(tr('Terminer l’inscription')),
      pied: [
        if (_message != null) Alerte(_message!, ton: Ton.erreur),
        Bouton(corr ? tr('Demander un nouvel examen') : tr('Terminer mon inscription'), action: _envoyer),
        if (!corr) Bouton(tr('Se déconnecter'), genre: Genre.discret, action: () => ref.read(sessionProvider.notifier).deconnecter()),
      ],
      enfants: [
        if (corr) ...[
          Alerte(motif.isEmpty ? tr('La Coordination demande une correction de votre inscription.') : tr('Message de la Coordination : « {motif} »', {'motif': motif}), ton: Ton.erreur),
          TitreEcran(tr('Inscription à corriger'), texte: tr('Corrigez votre profil si nécessaire, puis demandez un nouvel examen.')),
        ] else ...[
          Alerte(tr('Connecté avec Google : {email}', {'email': _moi?.email ?? ''}), ton: Ton.ok),
          TitreEcran(tr('Complétez votre inscription'), texte: tr('Ces informations sont obligatoires, comme pour une inscription classique. Aucun mot de passe : vous vous connectez avec Google.')),
        ],
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
          SectionIdentite(_s, _maj),
          SectionContact(_s, _maj),
          SectionEtudes(_s, _maj, avecVacation: !corr),
          if (!corr) SectionConditions(_s, _maj),
          if (!corr) Lien(tr('Supprimer mon compte'), action: () => ouvrirSuppression(Navigator.of(context))),
        ]),
      ],
    );
  }
}
