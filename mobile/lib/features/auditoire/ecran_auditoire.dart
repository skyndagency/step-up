import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/langue.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import 'auditoire.dart';
import 'promotion.dart';
import 'rejoindre.dart';
import 'tableau.dart';

/// « Mon auditoire » : confirmer sa promotion, rejoindre son CP, puis lire (ou publier) les communiqués.
class EcranAuditoire extends ConsumerStatefulWidget {
  const EcranAuditoire({super.key});
  @override
  ConsumerState<EcranAuditoire> createState() => _EcranAuditoireState();
}

class _EcranAuditoireState extends ConsumerState<EcranAuditoire> {
  bool _modifier = false;

  void _relire() {
    setState(() => _modifier = false);
    ref.invalidate(auditoireProvider);
    ref.invalidate(communiquesProvider);
    // Entrer dans l'auditoire confirme le matricule : l'accueil change aussi.
    ref.read(sessionProvider.notifier).actualiser().ignore();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final u = ref.watch(moiProvider);
    return EcranCharge<MonAuditoire>(
        etat: ref.watch(auditoireProvider),
        titre: tr('Mon auditoire'),
        retour: () => context.canPop() ? context.pop() : context.go(R.accueil),
        recharger: () {
          ref.invalidate(communiquesProvider);
          ref.invalidate(gestionProvider);
          ref.invalidate(campagneCpProvider);
          return ref.refresh(auditoireProvider.future);
        },
        enfants: (m) {
          final a = m.adhesion;
          if (a != null) return [Tableau(m, a, _relire)];
          // Le CP d'abord : l'étudiant ne remplit sa promotion que si son CP n'est pas encore là.
          if (m.aConfirmer && !_modifier && u?.inscription == 'validee') return [Rejoindre(m, _relire, aRemplir: () => setState(() => _modifier = true))];
          if (m.aConfirmer || _modifier) return [Promotion(m, _relire, key: ValueKey(m.annee))];
          final changer = Bouton(tr('Modifier ma promotion'), genre: Genre.discret, action: () => setState(() => _modifier = true));
          if (m.diplome) return [EtatVide(icone: 'check', titre: tr('Études terminées'), texte: tr('Vous avez indiqué avoir terminé vos études : aucun auditoire cette année.')), changer];
          if (u?.inscription == 'refusee') {
            return [EtatVide(icone: 'x', ton: Ton.erreur, titre: tr('Inscription refusée'), texte: tr('Corrigez votre profil et demandez un nouvel examen : vous pourrez ensuite rejoindre votre auditoire.')), Bouton(tr('Corriger mon profil'), action: () {
              context.push(R.corriger);
            })];
          }
          if (u != null && u.inscription.isNotEmpty && u.inscription != 'validee') {
            return [EtatVide(icone: 'clock', ton: Ton.attente, titre: tr('Inscription en attente de validation'), texte: tr('Vous pourrez rejoindre votre auditoire dès que la Coordination vous aura attribué un matricule.')), changer];
          }
          return [Rejoindre(m, _relire), changer];
        });
  }
}
