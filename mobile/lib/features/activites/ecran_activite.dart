import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../core/telephone.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/fichier_serveur.dart';
import '../../design/partage.dart';
import '../../design/theme.dart';
import 'activites.dart';
import 'carte_activite.dart';
import 'ecran_billet.dart';

/// Une activité en entier : réserver, payer, présenter son billet.
class EcranActivite extends ConsumerWidget {
  const EcranActivite(this.code, {super.key});
  final String code;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(langueProvider);
    final etat = ref.watch(activiteProvider(code));

    Future<void> payer(Activite a) async {
      await context.push(R.payer(a.code));
      if (context.mounted) actualiserActivites(ref);
    }

    Future<void> reserver(Activite a) async {
      try {
        await ref.read(apiProvider).post('/paiements/a/${Uri.encodeComponent(code)}/reserve/');
        if (context.mounted) dire(context, tr('Place réservée : votre billet est prêt.'));
      } catch (e) {
        if (context.mounted) dire(context, messageErreur(e));
      }
      // Une réponse perdue se voit ici : le billet apparaît si le serveur a réservé.
      if (context.mounted) actualiserActivites(ref);
    }

    Future<void> agenda(Activite a, DateTime debut) async {
      try {
        await ajouterAgenda(titre: a.titre, debut: debut, fin: a.fin ?? debut.add(const Duration(hours: 2)), lieu: a.lieu, note: 'STEP-Up', ics: _ics(a, debut));
      } catch (_) {
        if (context.mounted) dire(context, tr('L’agenda n’a pas pu être ouvert.'));
      }
    }

    List<Widget> pied(Activite a) {
      final b = a.billet;
      if (a.carte) return [Bouton(tr('Ouvrir le paiement'), icone: 'card', action: () => payer(a))];
      if (b != null) {
        return [Bouton(tr('Présenter mon billet'), icone: 'scan', action: () {
          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranBillet(b)));
        })];
      }
      if (a.paiementEnAttente) return [Bouton(tr('Reprendre le paiement'), icone: 'card', action: () => payer(a))];
      if (!a.ouverte) return const [];
      return [a.gratuite ? Bouton(tr('Réserver ma place'), icone: 'ticket', action: () => reserver(a)) : Bouton(tr('Participer · {m}', {'m': a.prix}), icone: 'card', action: () => payer(a))];
    }

    return EcranCharge<Activite>(
        etat: etat,
        titre: tr('Activité'),
        retour: () => context.canPop() ? context.pop() : context.go(R.accueil),
        recharger: () => ref.refresh(activiteProvider(code).future),
        pied: pied,
        enfants: (a) {
          final c = context.c, debut = a.debut;
          return [
            if (a.affiche)
              ClipRRect(borderRadius: rayon, child: AspectRatio(aspectRatio: 16 / 9, child: ImageServeur('/paiements/media/${a.code}/affiche/', libelle: tr('Affiche de l’activité'), defaut: ColoredBox(color: c.wash, child: Center(child: Icone('ticket', couleur: c.action)))))),
            Wrap(spacing: 8, runSpacing: 4, children: [Etiquette(a.nature), Etiquette(a.prix, ton: a.gratuite ? Ton.ok : Ton.info)]),
            TitreEcran(a.titre),
            if (a.billet != null) Alerte(tr('Vous êtes inscrit(e) : présentez votre billet à l’entrée.'), ton: Ton.ok),
            if (a.annulee)
              Alerte(tr('Cette activité est annulée.'), ton: Ton.erreur)
            else if (a.billet == null && !a.ouverte)
              Alerte(a.complete ? tr('C’est complet : plus de place disponible.') : tr('Les inscriptions sont fermées.'), ton: Ton.attente),
            Recu([
              (tr('Date'), quand(debut)),
              if (a.fin != null) (tr('Fin'), quand(a.fin)),
              if (a.lieu.isNotEmpty) (tr('Lieu'), a.lieu),
              if (a.heures != null) (tr('Durée'), tr('{n} heures', {'n': '${a.heures}'.replaceFirst(RegExp(r'\.0$'), '')})),
              (tr('Places'), placesDe(a)),
            ]),
            if (a.description.isNotEmpty) Text(a.description, style: context.corps.copyWith(color: c.ink)),
            if (a.modules.isNotEmpty) Bloc(ecart: 8, enfants: [TitrePartie(tr('Programme'), petit: true), for (final (i, m) in a.modules.indexed) Text('${i + 1}. $m', style: context.corps.copyWith(color: c.ink2))]),
            for (final p in a.photos)
              GestureDetector(
                  onTap: () => ouvrirFichier(context, ref, chemin: '/paiements/media/${a.code}/photo/${p['id']}/', titre: texte(p['caption']).isEmpty ? a.titre : texte(p['caption']), nom: 'photo.jpg', pdf: false),
                  child: ClipRRect(borderRadius: rayon, child: AspectRatio(aspectRatio: 16 / 9, child: ImageServeur('/paiements/media/${a.code}/photo/${p['id']}/', libelle: texte(p['caption']).isEmpty ? tr('Photo') : texte(p['caption']), defaut: ColoredBox(color: c.wash))))),
            if (debut != null && !a.annulee)
              Bouton(tr('Ajouter à mon agenda'), genre: Genre.secondaire, icone: 'clock', action: () => agenda(a, debut)),
            Bouton(tr('Partager'), genre: Genre.discret, icone: 'share', action: () => partager(context, ref, genre: 'activite', cible: a.code, titre: a.titre)),
          ];
        });
  }
}

String _ics(Activite a, DateTime debut) {
  String d(DateTime x) => '${x.toUtc().toIso8601String().substring(0, 19).replaceAll(RegExp('[-:]'), '')}Z';
  String t(String s) => s.replaceAllMapped(RegExp(r'[\\;,]'), (m) => '\\${m[0]}').replaceAll(RegExp(r'\s+'), ' ');
  return ['BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//STEP-Up//FR', 'BEGIN:VEVENT', 'UID:${a.code}@stepup', 'DTSTAMP:${d(DateTime.now())}', 'DTSTART:${d(debut)}', 'DTEND:${d(a.fin ?? debut.add(const Duration(hours: 2)))}', 'SUMMARY:${t(a.titre)}', 'LOCATION:${t(a.lieu)}', 'END:VEVENT', 'END:VCALENDAR', ''].join('\r\n');
}
