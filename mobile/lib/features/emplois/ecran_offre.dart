import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/reference.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import '../carte/carte_face.dart' show carteProvider;
import '../cohorte/cohorte.dart' show cohorteProvider, rangNiveau;
import '../stage/stage.dart';
import 'ecran_candidature.dart';
import 'ecran_postuler.dart';
import 'emplois.dart';

/// Une offre en entier, et ce qu'il faut pour y postuler.
class EcranOffre extends ConsumerWidget {
  const EcranOffre(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = ref.watch(emploisProvider), o = e.value?.offre(id), r = ref.watch(referenceProvider).value, niveau = ref.watch(moiProvider.select((u) => u?.niveau)) ?? '';
    final academique = o?.stageAcademique ?? false;
    final stage = academique ? ref.watch(stageProvider) : null, carte = o != null && !academique ? ref.watch(carteProvider) : null;
    final dossier = carte?.value?.etape == 'matricule' ? ref.watch(cohorteProvider) : null;
    void aller(Widget w) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => w));

    /// Ce qui empêche de postuler : texte, bouton et adresse. null : rien ne s'y oppose.
    ({String texte, String bouton, String adresse})? obstacle(Offre o, Emplois x) {
      if (academique) {
        final s = stage?.value;
        final c = s == null ? null : codePour(o, s.codes, x.candidatures);
        return c == null || c.code != null ? null : (texte: c.raison, bouton: tr('Ouvrir mon stage académique'), adresse: R.stage);
      }
      final etape = carte?.value?.etape;
      return switch (etape) {
        // Sans matricule, la carte ne dit pas si un dossier est déjà déposé : c'est lui qui ouvre les offres.
        'matricule' when dossier == null || dossier.isLoading || (dossier.value?.dossier?.brouillon ?? true) && !dossier.hasError => (texte: tr('Les stages professionnels et les emplois s’ouvrent après votre candidature à la Cohorte. Elle sera possible dès que votre matricule sera attribué.'), bouton: tr('Retour à l’accueil'), adresse: R.accueil),
        'cohorte' => (texte: tr('Les stages professionnels et les emplois sont réservés aux candidats de la Cohorte. Déposez d’abord votre dossier : il génère aussi votre carte de membre.'), bouton: tr('Ouvrir mon dossier'), adresse: R.cohorte),
        _ => null,
      };
    }

    return EcranCharge<Emplois>(
        etat: e,
        titre: tr('Offre'),
        retour: () => Navigator.pop(context),
        recharger: () async {
          if (academique) ref.invalidate(stageProvider);
          if (o != null && !academique) ref.invalidate(carteProvider);
          return ref.refresh(emploisProvider.future).then<void>((_) {});
        },
        enfants: (x) {
          if (o == null) return [EtatVide(icone: 'bag', titre: tr('Offre introuvable'), texte: tr('Cette offre n’est plus publiée.'))];
          final c = context.c, a = x.pour(o.id), b = a == null && o.ouverte ? obstacle(o, x) : null, min = rangNiveau[o.niveauMin], mien = rangNiveau[niveau];
          return [
            Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
              Wrap(spacing: 8, runSpacing: 4, children: [Etiquette(o.nomContrat), if (!o.ouverte) Etiquette(tr('Offre clôturée'), ton: Ton.erreur)]),
              Semantics(header: true, child: Text(o.titre, style: Textes.titleLg.copyWith(color: c.ink))),
              Text(o.entreprise, style: context.corps.copyWith(color: c.ink2)),
            ]),
            if (a != null) Alerte(tr('Vous avez postulé : {x}', {'x': a.etat.libelle}), ton: a.etat.ton),
            if (b != null) Alerte(b.texte, ton: Ton.attente, icone: 'key'),
            Recu([
              (tr('Lieu'), [o.ville, if (o.pays.isNotEmpty) r?.nomPays(o.pays) ?? o.pays].where((s) => s.isNotEmpty).join(', ')),
              if (o.limite.isNotEmpty) (tr('Date limite'), jour(lireDate(o.limite))),
              if (o.niveauMin.isNotEmpty) (tr('Niveau minimum'), r?.nomNiveau(o.niveauMin) ?? o.niveauMin),
              if (o.filieres.isNotEmpty) (tr('Filières'), o.filieres.join(', ')),
              if (o.salaire.isNotEmpty) (tr('Rémunération'), o.salaire),
              (tr('Référence'), o.reference),
            ], mono: {tr('Référence')}),
            if (min != null && mien != null && mien < min) Alerte(tr('Le niveau demandé est au-dessus du vôtre. Vous pouvez postuler, mais votre dossier peut être refusé.'), ton: Ton.attente),
            if (o.description.isNotEmpty) _texte(context, tr('Missions'), o.description),
            if (o.profil.isNotEmpty) _texte(context, tr('Profil recherché'), o.profil),
          ];
        },
        pied: (x) {
          if (o == null) return const [];
          final a = x.pour(o.id);
          if (a != null) return [Bouton(tr('Voir ma candidature'), action: () => aller(EcranCandidature(a.id)))];
          if (!o.ouverte) return const [];
          final b = obstacle(o, x);
          if (b != null) return [Bouton(b.bouton, icone: 'key', action: () => b.adresse == R.accueil ? context.go(R.accueil) : _detour(context, ref, b.adresse))];
          // Le code de stage doit être connu avant d'écrire la lettre.
          if (academique && !stage!.hasValue) return [Bouton(stage.hasError && !stage.isLoading ? tr('Réessayer') : tr('Chargement…'), action: stage.hasError && !stage.isLoading ? () => ref.invalidate(stageProvider) : null)];
          return [Bouton(tr('Postuler'), icone: 'send', action: () => aller(EcranPostuler(o)))];
        });
  }

  /// Va régler ce qui manque, puis relit la situation au retour.
  void _detour(BuildContext context, WidgetRef ref, String adresse) {
    context.push(adresse).then((_) {
      if (!context.mounted) return;
      ref.invalidate(stageProvider);
      ref.invalidate(carteProvider);
    });
  }

  Widget _texte(BuildContext context, String titre, String t) => Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [TitrePartie(titre), Text(t, style: context.corps.copyWith(color: context.c.ink2))]);
}
