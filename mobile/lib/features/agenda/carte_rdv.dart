import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/telephone.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../cv/pdf.dart' show lienSur;
import 'rendez_vous.dart';

/// Un rendez-vous : quand, où, qui demander, consignes, ajout à l'agenda du téléphone.
class CarteRdv extends StatelessWidget {
  const CarteRdv(this.r, {super.key, this.suivi, this.annuler, this.coordination = false});
  final RendezVous r;

  /// Ouvre la candidature liée. null : la carte est déjà dans la candidature.
  final VoidCallback? suivi;

  /// Vue de la Coordination ou de l'entreprise : le nom du candidat est affiché.
  final bool coordination;

  /// Annule le rendez-vous, avec un motif.
  final Future<void> Function()? annuler;

  Future<void> _agenda(BuildContext context) async {
    // Le texte de l'événement reste en français : il sort de l'application.
    final titre = '${r.convocation ? 'Convocation' : 'Entretien'} · ${coordination && r.etudiant.isNotEmpty ? r.etudiant : r.entreprise}', lieu = r.visio ? r.lien : r.adresse;
    final note = [r.offre, r.note, if (r.contact.isNotEmpty) 'Contact : ${r.contact} ${r.telephone}'.trim()].where((s) => s.isNotEmpty).join('\n\n');
    try {
      await ajouterAgenda(titre: titre, debut: r.debut, fin: r.fin, lieu: lieu, note: note, ics: fichierAgenda(id: r.id, titre: titre, debut: r.debut, fin: r.fin, lieu: lieu, note: note));
    } catch (_) {
      if (context.mounted) dire(context, tr('L’agenda n’a pas pu être ouvert.'));
    }
  }

  Future<void> _ouvrir(BuildContext context, Uri u) async {
    final ok = await ouvrirDehors(u);
    if (!ok && context.mounted) dire(context, tr('Aucune application ne peut ouvrir ce lien.'));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, venir = r.aVenir(), lien = r.visio ? lienSur(r.lien) : '';
    Widget ligne(String icone, String t, {TextDirection? sens}) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: Icone(icone, taille: 18, couleur: c.ink3)),
          const SizedBox(width: 8),
          Expanded(child: Text(t, textDirection: sens, style: context.corps.copyWith(color: c.ink2))),
        ]);
    return Bloc(accent: venir, enfants: [
      Wrap(spacing: 8, runSpacing: 4, children: [
        Etiquette(r.convocation ? tr('Convocation') : tr('Entretien'), ton: r.convocation ? Ton.ok : Ton.info),
        if (r.annule) Etiquette(tr('Annulé'), ton: Ton.erreur) else if (!venir) Etiquette(tr('Passé'), ton: Ton.attente),
      ]),
      MergeSemantics(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
        Text(jourComplet(lireDate(r.jour) ?? r.debut), style: Textes.subtitle.copyWith(color: c.ink, decoration: r.annule ? TextDecoration.lineThrough : null)),
        Text(r.visio ? tr('De {a} à {b}, heure de Kinshasa', {'a': r.de, 'b': r.a}) : tr('De {a} à {b}', {'a': r.de, 'b': r.a}), style: Textes.bodyStrong.copyWith(color: c.ink, decoration: r.annule ? TextDecoration.lineThrough : null)),
        if (coordination && r.etudiant.isNotEmpty) Text(r.etudiant, style: Textes.bodyStrong.copyWith(color: c.ink)),
        Text([r.entreprise, r.offre].where((s) => s.isNotEmpty).join(' · '), style: context.corps.copyWith(color: c.ink2)),
      ])),
      if (r.annule)
        Alerte(r.motif.isEmpty ? tr('Ce rendez-vous est annulé.') : tr('Rendez-vous annulé. Motif : {x}', {'x': r.motif}), ton: Ton.erreur)
      else ...[
        if (r.visio) ligne('play', r.lien.isEmpty ? tr('Visioconférence') : r.lien, sens: r.lien.isEmpty ? null : TextDirection.ltr) else if (r.adresse.isNotEmpty) ligne('home', '\u2068${r.adresse}\u2069'),
        if (r.contact.isNotEmpty) ligne('user', tr('Sur place, demander : {x}', {'x': r.contact})),
        if (r.note.isNotEmpty) ligne('mail', '\u2068${r.note}\u2069'),
        if (venir) ...[
          Bouton(tr('Ajouter à mon agenda'), icone: 'plus', action: () => _agenda(context)),
          if (lien.isNotEmpty) Bouton(tr('Rejoindre la visioconférence'), genre: Genre.secondaire, icone: 'ext', action: () => _ouvrir(context, Uri.parse(lien))),
          if (appel(r.telephone).path.length > 5) Bouton(tr('Appeler {x}', {'x': '\u2066${telephone(r.telephone)}\u2069'}), genre: Genre.secondaire, action: () => _ouvrir(context, appel(r.telephone))),
        ],
      ],
      if (annuler != null) Bouton(tr('Annuler le rendez-vous'), genre: Genre.discret, action: annuler),
      if (suivi != null) Bouton(tr('Voir la candidature'), genre: Genre.discret, action: suivi),
    ]);
  }
}
