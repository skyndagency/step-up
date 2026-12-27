import 'package:material_ui/material_ui.dart';

import '../core/fichiers.dart';
import '../core/langue.dart';
import '../core/sauvegarde.dart';
import 'composants.dart';
import 'jetons.dart';
import 'theme.dart';

/// Demande d'où vient le fichier (appareil photo, images, fichiers), puis le fait choisir. null : renoncé.
/// Lève [ErreurFichier] si le fichier est refusé.
Future<Fichier?> demanderFichier(BuildContext context, {required String titre, bool pdf = true, bool images = true, int max = tailleMax, int cote = 2000}) async {
  if (!images) return choisirFichier(Source.fichier, images: false, max: max);
  final s = await showModalBottomSheet<Source>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (x) => SafeArea(
          child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
                Semantics(header: true, child: Text(titre, style: Textes.title.copyWith(color: x.c.ink))),
                Rangee(icone: 'scan', titre: tr('Prendre une photo'), action: () => Navigator.pop(x, Source.camera)),
                Rangee(icone: 'image', titre: tr('Choisir une image'), action: () => Navigator.pop(x, Source.galerie)),
                if (pdf) Rangee(icone: 'inbox', titre: tr('Choisir un fichier'), detail: tr('PDF, JPG ou PNG'), action: () => Navigator.pop(x, Source.fichier)),
                Bouton(tr('Annuler'), genre: Genre.discret, action: () => Navigator.pop(x)),
              ]))));
  return s == null ? null : choisirFichier(s, pdf: pdf, images: images, max: max, cote: cote);
}

/// Ligne discrète : « Enregistrement… », « Enregistré à 14:05 », ou l'erreur.
class EtatEnregistrement extends StatelessWidget {
  const EtatEnregistrement(this.s, {super.key});
  final Sauvegarde s;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final c = context.c, h = s.faiteLe;
        final (t, ton) = switch (s.etat) {
          EtatSauvegarde.enCours => (tr('Enregistrement…'), c.ink3),
          EtatSauvegarde.modifie => (tr('Modifications non enregistrées'), c.ink3),
          EtatSauvegarde.erreur => (tr(s.erreur ?? 'La demande n’a pas abouti.'), c.err),
          EtatSauvegarde.ok => (h == null ? tr('Enregistrement automatique') : tr('Enregistré à {h}', {'h': '${h.hour.toString().padLeft(2, '0')}:${h.minute.toString().padLeft(2, '0')}'}), c.ink3),
        };
        return Semantics(liveRegion: s.etat == EtatSauvegarde.erreur, child: Text(t, style: Textes.caption.copyWith(color: ton)));
      });
}
