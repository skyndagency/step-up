import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/langue.dart';
import '../../design/composants.dart';
import '../../design/theme.dart';
import '../scanner/appareil.dart';
import 'campagnes.dart';

/// Ce que désigne un QR code montré par un CP : sa campagne (lien de l'affiche) ou son matricule (carte de membre).
({String campagne, String matricule}) lireQrCp(String s) {
  if (RegExp(r'/(?:c|campagne)/[A-Za-z0-9-]+').hasMatch(s)) return (campagne: codeCampagne(s), matricule: '');
  return (campagne: '', matricule: RegExp(r'\bETU-\d{2}-\d{4,8}(?:-[A-Z0-9])?\b').firstMatch(s.toUpperCase())?.group(0) ?? '');
}

/// Ouvre l'appareil photo. Une campagne s'ouvre aussitôt ; un matricule est rendu à l'appelant.
Future<String?> scannerMonCp(BuildContext context) async {
  final x = await Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<({String campagne, String matricule})>(builder: (_) => const _LecteurCp()));
  if (x == null || !context.mounted) return null;
  if (x.campagne.isEmpty) return x.matricule;
  context.push(R.campagne(x.campagne)).ignore();
  return null;
}

/// Bouton « Scanner le QR du CP ». [matricule] : que faire du matricule lu (sinon, aller à « Mon auditoire »).
class BoutonScannerCp extends StatelessWidget {
  const BoutonScannerCp({super.key, this.matricule, this.genre = Genre.principal});
  final ValueChanged<String>? matricule;
  final Genre genre;
  @override
  Widget build(BuildContext context) => Bouton(tr('Scanner le QR du CP'), icone: 'scan', genre: genre, action: () async {
        final m = await scannerMonCp(context);
        if (m == null || !context.mounted) return;
        matricule != null ? matricule!(m) : dire(context, tr('Ce QR code est celui d’une carte de membre. Demandez à votre CP le QR code de sa campagne.'));
      });
}

class _LecteurCp extends ConsumerStatefulWidget {
  const _LecteurCp();
  @override
  ConsumerState<_LecteurCp> createState() => _LecteurCpState();
}

class _LecteurCpState extends ConsumerState<_LecteurCp> {
  bool _fini = false, _inconnu = false;

  void _lu(String s) {
    if (_fini || !mounted) return;
    final x = lireQrCp(s);
    if (x.campagne.isEmpty && x.matricule.isEmpty) {
      if (!_inconnu) setState(() => _inconnu = true);
      return;
    }
    _fini = true;
    Navigator.of(context).pop(x);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: Barre(tr('QR code de mon CP'), retour: () => Navigator.of(context).pop()),
      body: SafeArea(
          child: Column(children: [
        Expanded(child: ref.watch(appareilProvider)(_lu)),
        Padding(
            padding: const EdgeInsets.all(16),
            child: _inconnu
                ? Alerte(tr('Ce QR code n’est pas celui d’un CP. Visez celui de la campagne de votre auditoire.'), ton: Ton.attente)
                : Text(tr('Visez le QR code affiché par votre chef de promotion.'), textAlign: TextAlign.center, style: context.corps)),
      ])));
}
