import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/api.dart';
import '../../../core/envoi.dart';
import '../../../core/langue.dart';
import '../../../core/lecture.dart';
import '../../../core/reseau.dart';
import '../../../core/session.dart';
import '../../../design/chargement.dart';
import '../../../design/composants.dart';
import '../../../design/jetons.dart';
import '../../../design/theme.dart';
import '../../carte/carte_face.dart';
import '../../coordination/coordination.dart' show initiales;
import '../../coordination/motif.dart';

/// Gestion des points (frontend/src/points/GestionPoints.jsx) : STEP-Up et la coordination de chaque université.
const racineGestion = '/points/gestion/', racineControle = '/points/controle/', cheminMoi = '/points/moi/';

/// Droits du compte connecté sur les points.
class Agent {
  Agent(this.j);
  final Json j;

  /// Peut consulter la gestion ; sinon, seulement le contrôle d'entrée.
  bool get admin => j['admin'] == true;
  bool get gerer => j['gerer'] == true;
  bool get controle => j['controle'] == true;

  /// Fixe et valide les budgets.
  bool get budgets => j['super'] == true;
  bool get stepup => texte(j['cote']) == 'STEPUP';
  String get universite => texte(j['universite']);
}

final agentProvider = FutureProvider.autoDispose((ref) async {
  if (ref.watch(moiProvider.select((u) => u?.id)) == null) return Agent(const {});
  return Agent(objet(objet(await lireGarde(ref, cheminMoi))['gestionnaire']));
}, retry: (_, _) => null);

/// Une réponse de la gestion des points, à l'adresse demandée.
final gestionProvider = FutureProvider.autoDispose.family<Object?, String>((ref, chemin) async => ref.watch(moiProvider.select((u) => u?.id)) == null ? null : await lireGarde(ref, chemin), retry: (_, _) => null);

/// Envoie une action, relit les écrans ouverts et dit le résultat. Vrai si elle est passée.
/// [fait] : relit le serveur quand la réponse s'est perdue.
Future<bool> agir(BuildContext context, WidgetRef ref, Future<dynamic> Function(Api api) envoi, {String? dit, String Function(Object? r)? resultat, Future<bool> Function(Api api)? fait}) async {
  final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider);
  Object? r;
  var passe = true;
  String? message;
  try {
    if (fait == null) {
      r = await envoi(api);
    } else {
      await envoyer(() async => r = await envoi(api), fait: () => fait(api));
    }
    message = r != null && resultat != null ? resultat(r) : dit;
  } on ErreurApi catch (e) {
    passe = false;
    message = messageEnvoi(e);
  }
  k.invalidate(gestionProvider);
  if (message != null && context.mounted) dire(context, message);
  return passe;
}

void ouvrirPage(BuildContext context, Widget w) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => w));

/// Écran de la gestion : lit [chemin] et les droits, puis affiche [enfants]. Relu en tirant vers le bas.
class PageGestion extends ConsumerWidget {
  const PageGestion({super.key, required this.titre, required this.chemin, required this.enfants, this.pied, this.onglets});
  final String titre, chemin;
  final Widget? onglets;
  final List<Widget> Function(Agent g, Object? d) enfants;
  final List<Widget> Function(Agent g, Object? d)? pied;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(langueProvider);
    final g = ref.watch(agentProvider), d = ref.watch(gestionProvider(chemin));
    final AsyncValue<(Agent, Object?)> etat = !g.hasValue ? g.whenData((x) => (x, null)) : d.whenData((x) => (g.requireValue, x));
    return EcranCharge<(Agent, Object?)>(
        etat: etat,
        titre: titre,
        onglets: onglets,
        ecart: 12,
        retour: () => retourGestion(context),
        recharger: () async {
          if (!g.hasValue) return ref.refresh(agentProvider.future);
          return ref.refresh(gestionProvider(chemin).future);
        },
        enfants: (x) => enfants(x.$1, x.$2),
        pied: pied == null ? null : (x) => pied!(x.$1, x.$2));
  }
}

void retourGestion(BuildContext context) => Navigator.of(context).canPop() ? Navigator.of(context).pop() : context.go(R.coord);

Widget corpsTexte(BuildContext context, String t) => Text(t, style: context.corps.copyWith(color: context.c.ink2));
Widget petitTexte(BuildContext context, String t) => Text(t, style: Textes.caption.copyWith(color: context.c.ink3));
String joint(Iterable<String?> l) => l.where((x) => x != null && x.isNotEmpty).join(' · ');

/// L'université d'un élément, ou tout STEP-Up.
String pourQui(Json x) => texte(x['universite']).isEmpty ? tr('Tout STEP-Up') : isole(texte(x['universite']));
String signe(int n) => sens('${n > 0 ? '+' : ''}$n');
String places(Json x, int n) => nombre(x['places']) > 0 ? '$n / ${nombre(x['places'])}' : '$n';

String nomCategorie(String c) => switch (c) {
      'REUNION' => tr('Réunion'),
      'PRESENCE' => tr('Présence'),
      'DEBAT' => tr('Débat'),
      'SORTIE' => tr('Sortie'),
      'CAMPAGNE' => tr('Campagne'),
      'CEREMONIE' => tr('Cérémonie'),
      'FORMATION' => tr('Formation'),
      'SPECTACLE' => tr('Spectacle'),
      _ => tr('Autre'),
    };
const categories = ['REUNION', 'PRESENCE', 'DEBAT', 'SORTIE', 'CAMPAGNE', 'CEREMONIE', 'FORMATION', 'SPECTACLE', 'AUTRE'];

/// Demande une remarque courte ; null : la personne a renoncé.
Future<String?> demanderRemarque(BuildContext context, {required String titre, required String texte, required String oui, String? libelle, List<String> modeles = const []}) =>
    demanderMotif(context, titre: titre, texte: texte, modeles: modeles, oui: oui, danger: false, max: 300, libelle: libelle);

/// Les deux accords d'un élément (STEP-Up et la coordination de l'université), et les actions de la personne connectée.
class EtatConseil extends ConsumerWidget {
  const EtatConseil(this.type, this.x, {super.key, this.apres});
  final String type;
  final Json x;

  /// Relit l'écran quand l'élément ne vient pas de [gestionProvider].
  final VoidCallback? apres;

  Future<void> _agir(BuildContext context, WidgetRef ref, String action, [String? motif]) async {
    await agir(context, ref, (api) => api.post('${racineGestion}conseil/$type/${x['id']}/', {'action': action, 'motif': ?motif}),
      dit: switch (action) { 'accorder' => tr('Accord donné : c’est en ligne.'), 'proposer' => tr('Proposé : l’autre côté est prévenu.'), _ => tr('Renvoyé avec votre remarque.') });
    if (context.mounted) apres?.call();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conseil = texte(x['conseil']), a = objet(x['accords']), gerer = ref.watch(agentProvider).value?.gerer ?? false;
    if (conseil == 'APPROUVE') return const SizedBox.shrink();
    String accord(String cle, String nom) => '${a[cle] == null ? '…' : '✓'} $nom';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
      if (conseil == 'PROPOSE') Alerte('${tr('Au conseil')} : ${accord('stepup', 'STEP-Up')} · ${accord('coordination', tr('Coordination'))}', ton: Ton.attente),
      if (conseil == 'REFUSE') Alerte('${tr('À revoir')} : ${texte(x['refus_motif'])}', ton: Ton.erreur),
      if (gerer && x['a_proposer'] == true) Bouton(tr('Proposer au conseil'), petit: true, icone: 'send', action: () => _agir(context, ref, 'proposer')),
      if (gerer && x['a_signer'] == true) ...[
        Bouton(tr('Donner mon accord'), petit: true, icone: 'check', action: () async {
          if (await confirmer(context, titre: tr('Valider en conseil'), texte: tr('Donner votre accord pour « {x} » ? Ce sera en ligne aussitôt.', {'x': texte(x['titre'])}), oui: tr('Donner mon accord')) && context.mounted) await _agir(context, ref, 'accorder');
        }),
        Bouton(tr('À revoir'), petit: true, genre: Genre.secondaire, action: () async {
          final m = await demanderRemarque(context, titre: tr('Que faut-il revoir ?'), texte: isole(texte(x['titre'])), oui: tr('Renvoyer'), libelle: tr('Votre remarque'));
          if (m != null && context.mounted) await _agir(context, ref, 'refuser', m);
        }),
      ],
    ]);
  }
}

/// Photo de la carte de membre, pour vérifier la personne à l'entrée ou au guichet.
class PhotoMembre extends StatelessWidget {
  const PhotoMembre(this.x, {super.key});
  final Json x;
  @override
  Widget build(BuildContext context) {
    final c = context.c, nom = texte(x['nom']), adresse = texte(x['photo_url']), image = photoCarte(adresse.isEmpty ? null : adresse);
    final defaut = Center(child: Text(initiales(nom), textScaler: TextScaler.noScaling, style: Textes.titleLg.copyWith(color: c.action)));
    return ClipRRect(
        borderRadius: rayon,
        child: Container(width: 104, height: 130, color: c.wash, child: image == null ? defaut : Image(image: ResizeImage(image, width: 320, policy: ResizeImagePolicy.fit), fit: BoxFit.cover, semanticLabel: tr('Photo de {x}', {'x': nom}), errorBuilder: (_, _, _) => defaut)));
  }
}

/// Recherche par matricule : saisie et bouton.
class ChercheMatricule extends StatefulWidget {
  const ChercheMatricule({super.key, required this.chercher, required this.oui});
  final Future<void> Function(String matricule) chercher;
  final String oui;
  @override
  State<ChercheMatricule> createState() => _ChercheMatriculeState();
}

class _ChercheMatriculeState extends State<ChercheMatricule> {
  final _t = TextEditingController();
  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = _t.text.trim();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
      Champ(tr('Matricule'), controle: _t, indice: 'ETU-…', icone: 'search', capitales: TextCapitalization.characters, change: (_) => setState(() {})),
      Bouton(widget.oui,
          genre: Genre.secondaire,
          action: m.isEmpty
              ? null
              : () {
                  FocusManager.instance.primaryFocus?.unfocus();
                  return widget.chercher(m.toUpperCase());
                }),
    ]);
  }
}
