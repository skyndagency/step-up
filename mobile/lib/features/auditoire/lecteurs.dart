import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/chargement.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'auditoire.dart';

/// Signes que l'étudiant laisse sous un communiqué : un seul à la fois.
Map<String, (String, String)> signes() => {'jaime': ('👍', tr('J’aime')), 'merci': ('🙏', tr('Merci')), 'recu': ('✅', tr('Bien reçu'))};

/// Sous un communiqué : les signes, et pour le CP « Qui a lu ».
class Signes extends ConsumerStatefulWidget {
  const Signes(this.x, {super.key, required this.gere});
  final Communique x;
  final bool gere;
  @override
  ConsumerState<Signes> createState() => _SignesState();
}

class _SignesState extends ConsumerState<Signes> {
  late String _mien = widget.x.signe;
  late Map<String, int> _n = widget.x.signes;
  bool _occupe = false;

  @override
  void didUpdateWidget(Signes ancien) {
    super.didUpdateWidget(ancien);
    if (!identical(ancien.x, widget.x) && !_occupe) {
      _mien = widget.x.signe;
      _n = widget.x.signes;
    }
  }

  Future<void> _poser(String k) async {
    if (_occupe) return;
    final avant = _mien, n = _n, suite = avant == k ? '' : k;
    setState(() {
      _occupe = true;
      _mien = suite;
      _n = {for (final x in {...n, if (suite.isNotEmpty) suite: n[suite] ?? 0}.entries) x.key: x.value + (x.key == suite ? 1 : 0) - (x.key == avant ? 1 : 0)};
    });
    try {
      await ref.read(apiProvider).post(widget.x.chemin, {'action': 'react', 'reaction': suite});
    } catch (e) {
      if (mounted) {
        setState(() {
          _mien = avant;
          _n = n;
        });
        dire(context, messageErreur(e));
      }
    }
    if (mounted) setState(() => _occupe = false);
  }

  @override
  Widget build(BuildContext context) {
    final x = widget.x;
    return Wrap(spacing: 8, runSpacing: 4, children: [
      for (final s in signes().entries)
        if (!x.mien || (_n[s.key] ?? 0) > 0) _Pastille('${s.value.$1} ${s.value.$2}', nombre: _n[s.key] ?? 0, choisi: _mien == s.key, action: x.mien ? null : () => _poser(s.key)),
      if (widget.gere && x.lectures != null && x.public != null) _Pastille(tr('Qui a lu : {a} sur {b}', {'a': x.lectures!, 'b': x.public!}), action: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EcranLecteurs(x)))),
    ]);
  }
}

class _Pastille extends StatelessWidget {
  const _Pastille(this.libelle, {this.nombre = 0, this.choisi = false, required this.action});
  final String libelle;
  final int nombre;
  final bool choisi;
  final VoidCallback? action;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
        button: action != null,
        selected: choisi,
        child: InkWell(
            onTap: action,
            borderRadius: BorderRadius.circular(24),
            child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(color: choisi ? c.wash : c.surface, borderRadius: BorderRadius.circular(24), border: Border.all(color: choisi ? c.brandIndigo : c.lineStrong)),
                        child: Text(nombre > 0 ? '$libelle · $nombre' : libelle, style: Textes.label.copyWith(color: choisi ? c.action : c.ink2)))))));
  }
}

final _lecteursProvider = FutureProvider.autoDispose.family<Json, int>((ref, id) async => await ref.read(apiProvider).get('/auditoires/communiques/$id/lecteurs/') as Json, retry: (_, _) => null);

/// Pour le CP et son adjoint : qui a lu ce communiqué, qui ne l'a pas encore lu.
class EcranLecteurs extends ConsumerStatefulWidget {
  const EcranLecteurs(this.x, {super.key});
  final Communique x;
  @override
  ConsumerState<EcranLecteurs> createState() => _EcranLecteursState();
}

class _EcranLecteursState extends ConsumerState<EcranLecteurs> {
  String _vue = 'unread';
  @override
  Widget build(BuildContext context) => EcranCharge<Json>(
      etat: ref.watch(_lecteursProvider(widget.x.id)),
      titre: tr('Qui a lu'),
      retour: () => Navigator.pop(context),
      recharger: () => ref.refresh(_lecteursProvider(widget.x.id).future),
      enfants: (j) {
        final c = context.c, l = liste(j[_vue]), x = widget.x;
        return [
          Text(x.titre.isEmpty ? x.contenu : x.titre, maxLines: 3, overflow: TextOverflow.ellipsis, style: context.corps.copyWith(color: c.ink2)),
          Filtres(options: {'unread': tr('Pas encore lu ({n})', {'n': liste(j['unread']).length}), 'read': tr('Lu ({n})', {'n': liste(j['read']).length})}, valeur: _vue, change: (v) => setState(() => _vue = v)),
          if (l.isEmpty) EtatVide(icone: _vue == 'read' ? 'eye' : 'check', titre: _vue == 'read' ? tr('Personne n’a encore lu.') : tr('Tout le monde a lu.'), texte: ''),
          for (final u in l)
            Bloc(key: ValueKey(u['id']), ecart: 2, marge: const EdgeInsets.all(12), enfants: [
              Text(texte(u['name']), style: Textes.bodyStrong.copyWith(color: c.ink)),
              Text([sens(texte(u['matricule'])), if (_vue == 'read') moment(texte(u['read_at'])), if (signes()[u['reaction']] case final s?) '${s.$1} ${s.$2}'].where((s) => s.isNotEmpty).join(' · '), style: Textes.caption.copyWith(color: c.ink3)),
            ]),
        ];
      });
}
