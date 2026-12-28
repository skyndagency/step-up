import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/langue.dart';
import '../../design/composants.dart';

/// Demande le motif envoyé à l'étudiant. null : la personne a renoncé.
Future<String?> demanderMotif(BuildContext context, {required String titre, required String texte, required List<String> modeles, required String oui, String initial = '', bool danger = true, int max = 500, String? libelle, bool facultatif = false}) =>
    Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => _EcranMotif(titre, texte, modeles, oui, initial, danger, max, libelle, facultatif)));

class _EcranMotif extends ConsumerStatefulWidget {
  const _EcranMotif(this.titre, this.texte, this.modeles, this.oui, this.initial, this.danger, this.max, this.libelle, this.facultatif);
  final String? libelle;
  final String titre, texte, oui, initial;
  final List<String> modeles;
  final bool danger, facultatif;
  final int max;
  @override
  ConsumerState<_EcranMotif> createState() => _EcranMotifState();
}

class _EcranMotifState extends ConsumerState<_EcranMotif> {
  late final _t = TextEditingController(text: widget.initial);
  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  void _ajouter(String m) => setState(() {
        final avant = _t.text.trim();
        if (avant.contains(m) || avant.length + m.length >= widget.max) return;
        _t.text = avant.isEmpty ? m : '$avant\n$m';
      });

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    final t = _t.text.trim();
    return Ecran(
        barre: Barre(widget.libelle ?? tr('Motif'), retour: () => Navigator.pop(context)),
        ecart: 16,
        pied: [Bouton(widget.oui, genre: widget.danger ? Genre.danger : Genre.principal, action: t.isEmpty && !widget.facultatif ? null : () => Navigator.pop(context, t)), Bouton(tr('Annuler'), genre: Genre.discret, action: () => Navigator.pop(context))],
        enfants: [
          TitreEcran(widget.titre, texte: widget.texte),
          Champ(widget.libelle ?? tr('Motif envoyé à l’étudiant'), controle: _t, facultatif: widget.facultatif, lignes: 4, max: widget.max, capitales: TextCapitalization.sentences, change: (_) => setState(() {})),
          if (widget.modeles.isNotEmpty) TitrePartie(tr('Motifs fréquents'), petit: true),
          for (final m in widget.modeles) Bouton(m, genre: Genre.secondaire, action: () => _ajouter(m)),
        ]);
  }
}
