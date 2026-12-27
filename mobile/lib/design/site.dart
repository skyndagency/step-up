import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../core/langue.dart';
import '../core/telephone.dart';
import 'composants.dart';

/// Propose d'ouvrir une page du site (« #/coord/points ») que l'application n'a pas encore.
Future<void> ouvrirSurSite(BuildContext context, String lien) async {
  final oui = await confirmer(context, titre: tr('Ouvrir sur le site ?'), texte: tr('Cette page se consulte pour l’instant sur stepup.oyobiso.org.'), oui: tr('Ouvrir le site'));
  if (oui && !await ouvrirDehors(Uri.parse('$siteUrl/$lien')) && context.mounted) dire(context, tr('Lien impossible à ouvrir.'));
}
