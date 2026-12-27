import 'package:flutter/widgets.dart';

import '../core/telephone.dart';

/// Écran confidentiel (bulletin, pièce d'identité) : ni capture, ni enregistrement vidéo, ni aperçu dans les applications récentes.
/// [actif] peut changer en cours de route. Deux écrans protégés superposés : la protection tombe avec le dernier.
class Protege extends StatefulWidget {
  const Protege({super.key, this.actif = true, required this.child});
  final bool actif;
  final Widget child;
  @override
  State<Protege> createState() => _ProtegeState();
}

class _ProtegeState extends State<Protege> {
  static int _nombre = 0;
  bool _compte = false;

  void _regler(bool oui) {
    if (oui == _compte) return;
    _compte = oui;
    final avant = _nombre;
    _nombre += oui ? 1 : -1;
    if ((avant > 0) != (_nombre > 0)) bloquerCaptures(_nombre > 0);
  }

  @override
  void initState() {
    super.initState();
    _regler(widget.actif);
  }

  @override
  void didUpdateWidget(Protege a) {
    super.didUpdateWidget(a);
    _regler(widget.actif);
  }

  @override
  void dispose() {
    _regler(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
