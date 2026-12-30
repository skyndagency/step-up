import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/fichiers.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reseau.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/fichiers_ui.dart';
import '../../design/jetons.dart';
import '../../design/portrait.dart';
import '../../design/theme.dart';

/// Photo de profil de l'étudiant (backend/accounts/photo.py). [demander] : inscription validée, et pas encore de photo.
typedef PhotoProfil = ({String adresse, bool demander});

const _chemin = '/profil/photo/';

/// Lue seulement une fois l'inscription validée : elle est demandée à ce moment-là.
final photoProfilProvider = FutureProvider.autoDispose<PhotoProfil>((ref) async {
  final pret = ref.watch(moiProvider.select((u) => u != null && u.etudiant && u.inscription == 'validee' ? u.id : null));
  if (pret == null) return (adresse: '', demander: false);
  final j = await lireGarde(ref, _chemin) as Json;
  return (adresse: texte(j['photo']), demander: j['demander'] == true);
}, retry: (_, _) => null);

/// Mémoire de l'application, sinon celle de la session : quand « Plus tard » a été touché.
final _remises = Expando<(int, DateTime)>();
String _cle(Api api) => api.cleMemoire('photo-plus-tard');

/// « Plus tard » touché il y a moins de 24 heures.
Future<bool> photoRemise(Api api) async {
  final r = _remises[api], d = r != null && r.$1 == api.session ? r.$2 : (api.garde ? DateTime.tryParse(await api.memoire!.lire(_cle(api)) ?? '') : null);
  return d != null && DateTime.now().difference(d).inHours < 24;
}

Future<void> _remettre(Api api) async {
  _remises[api] = (api.session, DateTime.now());
  if (api.garde) await api.memoire!.ecrire(_cle(api), DateTime.now().toIso8601String());
}

/// Choisit une photo et l'envoie. Vrai : elle est enregistrée.
Future<bool> _envoyer(BuildContext context, WidgetRef ref) async {
  try {
    final f = await demanderFichier(context, titre: tr('Ma photo'), pdf: false, cote: 1000);
    if (f == null || !context.mounted) return false;
    return await _faire(context, ref, () => ref.read(apiProvider).televerser(_chemin, f, champ: 'photo'), tr('Photo enregistrée.'));
  } on ErreurFichier catch (e) {
    if (context.mounted) dire(context, tr(e.message));
    return false;
  }
}

Future<bool> _faire(BuildContext context, WidgetRef ref, Future<dynamic> Function() f, String fait) async {
  // Le conteneur survit à la fenêtre fermée pendant l'envoi.
  final k = ProviderScope.containerOf(context, listen: false);
  try {
    await f();
    k.invalidate(photoProfilProvider);
    if (context.mounted) dire(context, fait);
    return true;
  } catch (e) {
    if (context.mounted) dire(context, messageErreur(e));
    return false;
  }
}

String _nom(WidgetRef ref) {
  final u = ref.watch(moiProvider);
  return u == null ? '' : '${u.prenom} ${u.nom}'.trim();
}

/// Fenêtre ouverte d'elle-même après la validation de l'inscription.
Future<void> demanderPhotoProfil(BuildContext context) async {
  final api = ProviderScope.containerOf(context, listen: false).read(apiProvider);
  final faite = await showModalBottomSheet<bool>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => const _Demande());
  if (faite != true) await _remettre(api);
}

class _Demande extends ConsumerStatefulWidget {
  const _Demande();
  @override
  ConsumerState<_Demande> createState() => _DemandeState();
}

class _DemandeState extends ConsumerState<_Demande> {
  Future<void> _ajouter() async {
    if (await _envoyer(context, ref) && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SafeArea(
        child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
              Center(child: Portrait('', nom: _nom(ref), taille: 112, accent: true)),
              const SizedBox(height: 4),
              Semantics(header: true, child: Text(tr('Ajoutez votre photo de profil'), textAlign: TextAlign.center, style: Textes.titleLg.copyWith(color: c.ink))),
              Text(tr('Votre inscription est validée. Il ne manque plus que votre visage : la Coordination et votre CP pourront vous reconnaître.'), textAlign: TextAlign.center, style: context.corps.copyWith(color: c.ink2)),
              Text(tr('Le visage de face, bien éclairé. Cette photo sert aussi à votre carte de membre si votre CV n’en a pas.'), textAlign: TextAlign.center, style: Textes.caption.copyWith(color: c.ink3)),
              const SizedBox(height: 4),
              Bouton(tr('Ajouter ma photo'), icone: 'image', action: _ajouter),
              Bouton(tr('Plus tard'), genre: Genre.discret, action: () => Navigator.pop(context)),
            ])));
  }
}

/// Accueil : rappel discret tant que la photo manque.
class RappelPhoto extends ConsumerWidget {
  const RappelPhoto({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Rangee(icone: 'image', titre: tr('Ajoutez votre photo de profil'), detail: tr('La Coordination et votre CP pourront vous reconnaître.'), action: () => _envoyer(context, ref));
}

/// « Mon profil » : ajouter, changer ou retirer sa photo.
class MaPhoto extends ConsumerWidget {
  const MaPhoto({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(photoProfilProvider).value;
    if (p == null || p.adresse.isEmpty && !p.demander) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
      Center(child: Portrait(p.adresse, nom: _nom(ref), taille: 112, accent: true)),
      Bouton(p.adresse.isEmpty ? tr('Ajouter ma photo') : tr('Changer la photo'), genre: Genre.secondaire, icone: 'image', action: () => _envoyer(context, ref)),
      if (p.adresse.isNotEmpty) Bouton(tr('Retirer la photo'), genre: Genre.discret, action: () => _faire(context, ref, () => ref.read(apiProvider).post(_chemin, {'retirer': true}), tr('Photo retirée.'))),
      Text(tr('Vue par la Coordination, par votre CP et aux contrôles d’entrée. Elle sert aussi à votre carte de membre si votre CV n’a pas de photo.'), textAlign: TextAlign.center, style: Textes.caption.copyWith(color: context.c.ink3)),
    ]);
  }
}
