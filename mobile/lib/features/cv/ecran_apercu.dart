import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/session.dart';
import '../../design/apercu_pdf.dart';
import '../carte/carte_face.dart' show photoDonnees;
import 'editeur.dart';
import 'pdf.dart';

/// Octets de la photo du CV : seulement depuis notre serveur, ou embarqués.
Future<Uint8List?> lirePhotoCv(Api api, String? adresse) async {
  final o = photoDonnees(adresse);
  if (o != null || adresse == null || !adresse.startsWith('/api/cv/photo/?t=')) return o;
  return api.octets(adresse.substring('/api'.length));
}

/// Aperçu et partage du CV en PDF.
class EcranApercuCv extends ConsumerWidget {
  const EcranApercuCv(this.cvSource, {super.key, this.titre});
  final Json cvSource;

  /// Titre de l'écran ; null : « Aperçu du CV ».
  final String? titre;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nom = '${(cvSource['personal'] as Map?)?['full_name'] ?? ''}'.trim(), api = ref.read(apiProvider);
    return EcranPdf(
        titre: titre ?? tr('Aperçu du CV'),
        fichier: 'CV - ${nom.isEmpty ? 'STEP-Up' : nom}',
        faire: () async {
          final cv = copie(cvSource), voulue = cv['show_passport_photo'] == true && cv['passport_photo_url'] != null;
          Uint8List? photo;
          if (voulue) {
            try {
              photo = await lirePhotoCv(api, cv['passport_photo_url'] as String?);
            } on ErreurApi {
              photo = null;
            }
          }
          return (octets: await construireCvPdf(cv, photo: photo), avis: voulue && photo == null ? tr('La photo n’a pas pu être chargée : ce PDF est sans photo.') : '');
        });
  }
}
