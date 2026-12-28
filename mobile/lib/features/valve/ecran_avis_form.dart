import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/envoi.dart';
import '../../core/fichiers.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/fichiers_ui.dart';
import '../../design/formulaire.dart';
import 'valve.dart';

/// Publier un avis officiel, visible par tous les comptes ou, avec [etablissement], par les étudiants de l'université. Un avis ne se modifie pas : on le retire et on en publie un autre.
class EcranAvisForm extends ConsumerStatefulWidget {
  const EcranAvisForm({super.key, this.etablissement = false});
  final bool etablissement;
  @override
  ConsumerState<EcranAvisForm> createState() => _EcranAvisFormState();
}

class _EcranAvisFormState extends ConsumerState<EcranAvisForm> {
  final _titre = TextEditingController(), _description = TextEditingController();
  Fichier? _f;
  bool _epingle = false, _envoi = false;
  String? _erreur;

  /// Avis resté sans réponse : ceux d'avant, son titre, le poids du fichier, et tout ce qui a été envoyé.
  (Set<int>, String, int, (Fichier?, String, String, bool))? _perdu;

  (Fichier?, String, String, bool) get _saisi => (_f, _titre.text.trim(), _description.text.trim(), _epingle);

  @override
  void dispose() {
    _titre.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _choisir() async {
    try {
      final f = await demanderFichier(context, titre: tr('Document de l’avis'), max: 10 * 1024 * 1024);
      if (f == null || !mounted) return;
      setState(() {
        _f = f;
        _erreur = null;
      });
    } on ErreurFichier catch (e) {
      if (mounted) setState(() => _erreur = tr(e.message));
    }
  }

  Future<bool> _parti(Api api) async => (await lireAvis(api)).any((x) => !_perdu!.$1.contains(x.id) && x.titre == _perdu!.$2 && x.taille == _perdu!.$3);

  Future<void> _publier() async {
    final k = ProviderScope.containerOf(context, listen: false), api = ref.read(apiProvider), titre = _titre.text.trim();
    setState(() => _erreur = _f == null
        ? tr('Choisissez un fichier PDF ou une image.')
        : titre.length < 4
            ? tr('Titre trop court : 4 caractères au moins.')
            : null);
    if (_erreur != null || !await confirmer(context, titre: tr('Publier cet avis ?'), texte: widget.etablissement ? tr('Tous vos étudiants reçoivent une notification. Vérifiez le document et le titre.') : tr('Tous les comptes STEP-Up reçoivent une notification. Vérifiez le document et le titre.'), oui: tr('Publier')) || !mounted) return;
    setState(() => _envoi = true);
    var poste = false, ancien = false;
    try {
      if (_perdu == null || !await _parti(api)) {
        _perdu = ({for (final x in await lireAvis(api)) x.id}, titre, _f!.octets.length, _saisi);
        poste = true;
        await envoyer(() => api.televerser('/valve/', _f, champs: {'category': widget.etablissement ? 'student' : 'public', 'title': titre, 'description': _description.text.trim(), 'pinned': _epingle ? '1' : ''}), fait: () => _parti(api));
      } else {
        ancien = _perdu!.$4 != _saisi;
      }
    } on ErreurApi catch (e) {
      k.invalidate(valveProvider);
      if (poste && !incertain(e)) _perdu = null;
      if (mounted) {
        setState(() {
          _erreur = poste ? messageEnvoi(e) : messageErreur(e);
          _envoi = false;
        });
      }
      return;
    } catch (_) {
      if (mounted) setState(() => _envoi = false);
      rethrow;
    }
    k.invalidate(valveProvider);
    if (!mounted) return;
    dire(context, ancien ? tr('L’avis était déjà publié, dans sa première version. Pour le corriger, retirez-le et publiez-en un autre.') : tr('Avis publié.'));
    fermer(context);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(langueProvider);
    return EcranFormulaire(
        titre: tr('Nouvel avis officiel'),
        modifie: () => _f != null || _titre.text.trim().isNotEmpty || _description.text.trim().isNotEmpty,
        envoi: _envoi,
        erreur: _erreur,
        boutons: [Bouton(tr('Publier'), icone: 'send', action: _publier)],
        enfants: [
          Alerte(widget.etablissement ? tr('L’avis est visible par vos étudiants. Il ne se modifie pas ensuite : pour corriger, retirez-le et publiez-en un autre.') : tr('L’avis est visible par tous. Il ne se modifie pas ensuite : pour corriger, retirez-le et publiez-en un autre.')),
          Rangee(icone: _f == null ? 'plus' : 'check', titre: _f?.nom ?? tr('Choisir un fichier'), detail: _f == null ? tr('PDF ou image · 10 Mo au plus') : poids(_f!.octets.length), action: _choisir),
          Champ(tr('Titre'), controle: _titre, max: 120, capitales: TextCapitalization.sentences),
          Champ(tr('Description'), controle: _description, facultatif: true, lignes: 3, max: 400, capitales: TextCapitalization.sentences),
          Coche(tr('Épingler en tête'), valeur: _epingle, change: (v) => setState(() => _epingle = v)),
        ]);
  }
}
