import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/apercu_pdf.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import 'activites.dart';
import 'carte_activite.dart';
import 'ecran_billet.dart';
import 'recu.dart';

/// Activités proposées, billets d'entrée et reçus.
class EcranActivites extends ConsumerStatefulWidget {
  const EcranActivites({super.key});
  @override
  ConsumerState<EcranActivites> createState() => _EcranActivitesState();
}

class _EcranActivitesState extends ConsumerState<EcranActivites> {
  bool _mes = false;

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    void retour() => context.canPop() ? context.pop() : context.go(R.accueil);
    final choix = BandeOnglets(options: {'a': tr('À venir'), 'b': tr('Mes billets')}, valeur: _mes ? 'b' : 'a', change: (v) => setState(() => _mes = v == 'b'));
    if (_mes) {
      return EcranCharge<MesBillets>(etat: ref.watch(billetsProvider), titre: tr('Activités et billets'), onglets: choix, retour: retour, recharger: () => ref.refresh(billetsProvider.future), longue: true, enfants: _billets);
    }
    return EcranCharge<List<Activite>>(
        etat: ref.watch(activitesProvider),
        titre: tr('Activités et billets'),
        onglets: choix,
        retour: retour,
        recharger: () {
          ref.invalidate(diffusionProvider);
          return ref.refresh(activitesProvider.future);
        },
        longue: true, enfants: (l) => [
              const _CodePaiement(),
              if (l.isEmpty) EtatVide(icone: 'ticket', titre: tr('Aucune activité à venir'), texte: tr('Les formations, ateliers et événements annoncés pour vous s’affichent ici.')),
              for (final a in l) CarteActivite(a, key: ValueKey(a.code)),
            ]);
  }

  List<Widget> _billets(MesBillets x) => [
        if (x.billets.isEmpty) EtatVide(icone: 'ticket', titre: tr('Aucun billet'), texte: tr('Réservez ou payez une activité : son QR code d’entrée s’affichera ici.')),
        for (final b in x.billets)
          Rangee(
              icone: 'ticket',
              titre: b.titre,
              detail: [quand(b.debut), if (b.lieu.isNotEmpty) b.lieu, if (!b.valable) tr('Annulé') else if (b.entree.isNotEmpty) tr('Entrée validée')].join(' · '),
              action: b.valable ? () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranBillet(b))) : null),
        if (x.paiements.isNotEmpty) TitrePartie(tr('Mes paiements')),
        for (final p in x.paiements) _Paiement(p),
      ];
}

class _Paiement extends ConsumerWidget {
  const _Paiement(this.p);
  final Json p;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (l, ton) = switch (p['status']) {
      'confirmed' => (tr('Confirmé'), Ton.ok),
      'pending' => (tr('En attente'), Ton.attente),
      _ => (tr('Non abouti'), Ton.erreur),
    };
    final a = objet(p['activity']);
    return Bloc(ecart: 8, enfants: [
      Align(alignment: AlignmentDirectional.centerStart, child: Etiquette(l, ton: ton)),
      TitrePartie(texte(a['title']), petit: true),
      Text([p['method'] == 'gratuit' ? tr('Gratuit') : montant(p['amount'], texte(p['currency'])), jour(lireDate(p['created_at'])), sens(texte(p['reference'])), [tr(texte(p['method_label'])), texte(p['operator_label'])].where((x) => x.isNotEmpty && x != tr('Gratuit')).join(' ')].where((x) => x.isNotEmpty).join(' · ')),
      if (p['status'] == 'confirmed') Bouton(tr('Voir le reçu (PDF)'), icone: 'dl', petit: true, genre: Genre.secondaire, action: () {
        final u = ref.read(moiProvider), nom = [u?.prenom, u?.nom, u?.postnom].whereType<String>().where((x) => x.isNotEmpty).join(' ');
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranPdf(titre: tr('Reçu'), fichier: 'Recu ${texte(p['reference'])}', faire: () async => (octets: await recuPdf(p, nom), avis: ''))));
      }),
      if (p['status'] == 'pending') Bouton(tr('Reprendre le paiement'), petit: true, genre: Genre.secondaire, action: () {
        context.push(R.payer(texte(a['code']))).then((_) {
          if (context.mounted) actualiserActivites(ref);
        });
      }),
    ]);
  }
}

/// « pay k7m2q », « K7M2Q » → « PAY-K7M2Q ». Vide : ce n'est pas un code de paiement.
String codePaiement(String s) {
  final lien = RegExp(r'/p/(PAY-[A-Za-z0-9]{5})').firstMatch(s)?.group(1);
  var c = (lien ?? s).trim().toUpperCase().replaceFirst(RegExp(r'^PAY[\s-]+'), '').replaceAll(RegExp('[^A-Z0-9]'), '');
  if (c.length == 8 && c.startsWith('PAY')) c = c.substring(3);
  return c.length == 5 ? 'PAY-$c' : '';
}

/// Ouvrir une activité avec le code de son affiche.
class _CodePaiement extends StatefulWidget {
  const _CodePaiement();
  @override
  State<_CodePaiement> createState() => _CodePaiementState();
}

class _CodePaiementState extends State<_CodePaiement> {
  final _code = TextEditingController();
  bool _ouvert = false;
  String? _erreur;
  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _aller() {
    final c = codePaiement(_code.text);
    setState(() => _erreur = c.isEmpty ? tr('Le code commence par PAY-, suivi de 5 caractères.') : null);
    if (c.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    context.push(R.activite(c));
  }

  @override
  Widget build(BuildContext context) => !_ouvert
      ? Rangee(icone: 'key', titre: tr('J’ai un code de paiement'), detail: tr('Il est écrit sur l’affiche de l’activité.'), action: () => setState(() => _ouvert = true))
      : Bloc(enfants: [
          Champ(tr('Code de paiement'), controle: _code, focusInitial: true, indice: 'PAY-XXXXX', capitales: TextCapitalization.characters, action: TextInputAction.go, valider: _aller, erreur: _erreur),
          Bouton(tr('Ouvrir l’activité'), petit: true, action: _aller),
        ]);
}
