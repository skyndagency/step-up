import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'campagnes.dart';

/// « Notre CP n'est pas encore enregistré » : le serveur rédige le message, la personne le relit avant de l'envoyer.
class DemandeActivation extends ConsumerStatefulWidget {
  const DemandeActivation({super.key});
  @override
  ConsumerState<DemandeActivation> createState() => _DemandeActivationState();
}

class _DemandeActivationState extends ConsumerState<DemandeActivation> {
  final _precision = TextEditingController();
  bool _ouvert = false;
  String _message = '';
  String? _erreur;
  Timer? _attente;
  int _tour = 0;
  @override
  void dispose() {
    _attente?.cancel();
    _precision.dispose();
    super.dispose();
  }

  Future<void> _apercu() async {
    final n = ++_tour;
    try {
      final d = await ref.read(apiProvider).post('/campagnes/activation/', {'kind': 'auditoire', 'detail': _precision.text.trim(), 'preview': true}) as Json;
      if (mounted && n == _tour) setState(() => _message = texte(d['message']));
    } catch (e) {
      if (mounted && n == _tour) setState(() => _erreur = messageErreur(e));
    }
  }

  Future<void> _envoyer() async {
    setState(() => _erreur = null);
    try {
      await ref.read(apiProvider).post('/campagnes/activation/', {'kind': 'auditoire', 'detail': _precision.text.trim()});
      if (!mounted) return;
      setState(() => _ouvert = false);
      ref.invalidate(activationsProvider);
      dire(context, tr('Message envoyé à la Coordination.'));
    } catch (e) {
      if (mounted) setState(() => _erreur = messageErreur(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, l = ref.watch(activationsProvider).value;
    if (l == null) return const SizedBox.shrink();
    final d = l.where((x) => x['kind'] == 'auditoire').firstOrNull, encours = d?['status'] == 'open';
    return Bloc(enfants: [
      TitrePartie(tr('Votre CP n’est pas encore sur STEP-Up ?'), petit: true),
      if (encours)
        Alerte(tr('Message envoyé le {x} : la Coordination s’en occupe.', {'x': isole(jour(lireDate(d!['created_at'])))}), ton: Ton.attente)
      else ...[
        Text(tr('Prévenez la Coordination : un message est envoyé en votre nom, et vous serez prévenu(e) de la suite.'), style: context.corps.copyWith(color: c.ink2)),
        if (d?['status'] == 'done') Text([tr('Demande précédente traitée le {x}.', {'x': isole(jour(lireDate(d!['done_at'])))}), if (texte(d['note']).isNotEmpty) texte(d['note'])].join(' '), style: Textes.caption.copyWith(color: c.ink3)),
        if (!_ouvert)
          Bouton(tr('Notre CP n’est pas enregistré'), genre: Genre.secondaire, action: () {
            setState(() => _ouvert = true);
            _apercu();
          })
        else ...[
          Champ(tr('Précision'), controle: _precision, facultatif: true, max: 400, indice: tr('Nom ou téléphone du CP pressenti'), change: (_) {
            _attente?.cancel();
            _attente = Timer(const Duration(milliseconds: 600), _apercu);
          }),
          Text(tr('Message envoyé en votre nom').toUpperCase(), style: Textes.overline.copyWith(color: c.ink3)),
          Text(_message.isEmpty ? '…' : _message, style: context.corps.copyWith(color: c.ink)),
          if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
          Bouton(tr('Envoyer à la Coordination'), action: _message.isEmpty ? null : _envoyer),
          Bouton(tr('Annuler'), genre: Genre.discret, action: () => setState(() => _ouvert = false)),
        ],
      ],
    ]);
  }
}
