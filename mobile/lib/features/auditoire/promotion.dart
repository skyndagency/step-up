import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/langue.dart';
import '../../core/reference.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import 'auditoire.dart';

/// Confirmation de la promotion, une fois par année académique.
class Promotion extends ConsumerStatefulWidget {
  const Promotion(this.m, this.fait, {super.key});
  final MonAuditoire m;
  final VoidCallback fait;
  @override
  ConsumerState<Promotion> createState() => _PromotionState();
}

class _PromotionState extends ConsumerState<Promotion> {
  late String _universite = widget.m.universite, _filiere = widget.m.filiere, _vacation = widget.m.vacation;
  late String _promotion = widget.m.aConfirmer && widget.m.suggestion.isNotEmpty ? widget.m.suggestion : widget.m.promotion;
  late final _groupe = TextEditingController(text: widget.m.groupe);
  String? _erreur;
  @override
  void dispose() {
    _groupe.dispose();
    super.dispose();
  }

  Future<void> _envoyer() async {
    final diplome = _promotion == 'dip';
    final faute = _universite.isEmpty
        ? tr('Indiquez votre université.')
        : _filiere.isEmpty
            ? tr('Indiquez votre filière.')
            : _promotion.isEmpty
                ? tr('Choisissez votre promotion.')
                : _vacation.isEmpty && !diplome
                    ? tr('Choisissez votre vacation : jour ou soir.')
                    : null;
    setState(() => _erreur = faute);
    if (faute != null) return;
    try {
      await ref.read(apiProvider).post('/auditoires/profile/', {'university': _universite, 'filiere': _filiere, 'promotion': _promotion, 'groupe': _groupe.text.trim(), 'vacation': _vacation});
      if (!mounted) return;
      dire(context, tr('Promotion confirmée.'));
      widget.fait();
    } catch (e) {
      if (mounted) setState(() => _erreur = messageErreur(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = ref.watch(referenceProvider).value, m = widget.m;
    if (r == null) return const Squelette(hauteur: 320);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
      TitreEcran(tr('Votre promotion {x}', {'x': m.annee}), texte: tr('Confirmez-la une fois par année : elle vous relie à l’auditoire de votre CP.')),
      ChampListe(tr('Université ou institut'), valeur: _universite, choix: r.universites, libre: true, recherche: tr('Rechercher par nom ou par sigle'), indice: tr('Rechercher'), change: (x) => setState(() => _universite = x.valeur)),
      ChampListe(tr('Filière'), valeur: _filiere, choix: r.filieres, libre: true, indice: tr('Choisir ou écrire'), change: (x) => setState(() => _filiere = x.valeur)),
      ChampListe(tr('Promotion'), valeur: _promotion.isEmpty ? '' : m.nomPromotion(_promotion), choix: [for (final x in m.promotions.entries) Choix(x.key, x.value)], change: (x) => setState(() => _promotion = x.valeur)),
      if (_promotion != 'dip') ...[
        ChoixSegments(libelle: tr('Vacation'), options: {'jour': tr('Jour'), 'soir': tr('Soir')}, valeur: _vacation, change: (v) => setState(() => _vacation = v)),
        Champ(tr('Groupe'), controle: _groupe, facultatif: true, max: 40, indice: tr('Ex. Groupe A'), action: TextInputAction.done),
      ],
      if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
      Bouton(tr('Confirmer ma promotion'), action: _envoyer),
    ]);
  }
}
