import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/protection.dart';
import '../../design/theme.dart';
import 'ecran_election.dart';
import 'elections.dart';

enum _Etape { choix, relecture, recu, sansRecu }

/// Le vote : choisir, relire, valider avec le jeton, garder le reçu.
/// Les choix et le jeton ne quittent la mémoire de cet écran que pour l'envoi au serveur.
class EcranVote extends ConsumerStatefulWidget {
  const EcranVote(this.e, {super.key});
  final Election e;
  @override
  ConsumerState<EcranVote> createState() => _EcranVoteState();
}

class _EcranVoteState extends ConsumerState<EcranVote> {
  final _b = Bulletin(), _jeton = TextEditingController();
  _Etape _etape = _Etape.choix;
  Json _recu = const {};
  String? _erreur, _erreurJeton;
  bool _envoi = false;

  /// Un envoi est resté sans réponse : lui seul peut expliquer un vote déjà enregistré.
  bool _incertain = false;
  Election get e => widget.e;

  @override
  void dispose() {
    _jeton.dispose();
    super.dispose();
  }

  Future<void> _voter() async {
    final jeton = _jeton.text.trim().toUpperCase();
    if (!RegExp(r'^VOTE-[A-Z0-9]{4}-[A-Z0-9]{4}$').hasMatch(jeton)) return setState(() => _erreurJeton = tr('Jeton incomplet : VOTE-XXXX-XXXX.'));
    if (_envoi) return;
    setState(() {
      _envoi = true;
      _erreur = _erreurJeton = null;
    });
    final api = ref.read(apiProvider);
    try {
      final d = await api.post('/elections/${e.id}/vote/', {'token': jeton, 'choices': _b.corps(e)}) as Json;
      if (mounted) _finir(_Etape.recu, d);
    } on ErreurApi catch (x) {
      // Réponse perdue ou refus : la liste d'émargement dit si le vote est déjà enregistré.
      var vote = false;
      if (x.reseau || x.code >= 500) _incertain = true;
      if (_incertain && (x.reseau || x.code >= 500 || x.code == 409)) {
        try {
          vote = Election(await api.get('/elections/${e.id}/') as Json).aVote;
        } on ErreurApi {
          // On ne sait pas encore : la personne peut réessayer, le serveur refuse un second vote.
        }
      }
      if (!mounted) return;
      if (vote) return _finir(_Etape.sansRecu);
      setState(() => _erreur = messageErreur(x));
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  void _finir(_Etape etape, [Json recu = const {}]) {
    _b.choix.clear();
    _jeton.clear();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _etape = etape;
      _recu = recu;
    });
  }

  @override
  Widget build(BuildContext context) {
    final fini = _etape.index >= _Etape.recu.index;
    void retour() {
      if (_envoi) return;
      if (_etape == _Etape.relecture) return setState(() => _etape = _Etape.choix);
      Navigator.pop(context, fini);
    }

    return PopScope(
        canPop: false,
        onPopInvokedWithResult: (sorti, _) {
          if (!sorti) retour();
        },
        // Le reçu, lui, reste à noter ou à photographier : il n'est affiché qu'une fois.
        child: Protege(
            actif: !fini,
            child: switch (_etape) {
              _Etape.choix => _choix(retour),
              _Etape.relecture => _relecture(retour),
              _ => _fin(retour),
            }));
  }

  Widget _choix(VoidCallback retour) {
    final c = context.c, manque = _b.manquants(e);
    return Ecran(
        key: const ValueKey(_Etape.choix),
        ecart: 16,
        barre: Barre(tr('Mon bulletin'), retour: retour),
        pied: [
          if (manque.isNotEmpty) Text(tr('Choix obligatoire pour : {x}', {'x': manque.map((p) => p.titre).join(', ')}), textAlign: TextAlign.center, style: Textes.caption.copyWith(color: c.ink3)),
          Bouton(tr('Relire mon bulletin'), action: manque.isEmpty ? () => setState(() => _etape = _Etape.relecture) : null),
        ],
        enfants: [
          Alerte(tr('Vote secret et unique. Un poste sans choix compte comme vote blanc, s’il est permis.')),
          for (final p in e.postes) ...[
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              TitrePartie(p.titre),
              Text(p.sieges == 1 ? tr('Choisissez 1 candidat') : tr('{a} choisi(s) sur {b}', {'a': _b.pour(p).length, 'b': p.sieges}), style: Textes.caption.copyWith(color: c.ink3)),
            ]),
            if (p.candidats.isEmpty) Text(tr('Aucun candidat pour ce poste.'), style: context.corps.copyWith(color: c.ink3)),
            for (final x in p.candidats)
              LigneCandidat(e.id, x, choisi: _b.pour(p).contains(x.id), action: () {
                if (_b.basculer(p, x.id)) {
                  setState(() {});
                } else {
                  dire(context, tr('{n} choix au plus : retirez d’abord un candidat.', {'n': p.sieges}));
                }
              }),
          ],
        ]);
  }

  Widget _relecture(VoidCallback retour) {
    final c = context.c;
    return Ecran(
        key: const ValueKey(_Etape.relecture),
        ecart: 16,
        barre: Barre(tr('Vérifier et valider'), retour: retour),
        pied: [Bouton(tr('Valider mon vote'), icone: 'vote', action: _voter), Bouton(tr('Modifier mes choix'), genre: Genre.discret, action: _envoi ? null : retour)],
        enfants: [
          TitreEcran(tr('Relisez votre bulletin'), texte: tr('Une fois validé, le vote ne peut plus être modifié.')),
          Recu([for (final p in e.postes) (p.titre, _b.pour(p).isEmpty ? tr('Vote blanc') : [for (final x in p.candidats) if (_b.pour(p).contains(x.id)) x.nom].join(', '))]),
          Champ(tr('Mon jeton de vote'), controle: _jeton, indice: 'VOTE-XXXX-XXXX', icone: 'key', capitales: TextCapitalization.characters, actif: !_envoi, max: 14, action: TextInputAction.done, aide: tr('Reçu à l’enrôlement.'), erreur: _erreurJeton),
          if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur),
          Text(tr('Votre nom est coché sur la liste d’émargement, sans aucun lien avec le bulletin.'), style: Textes.caption.copyWith(color: c.ink3)),
        ]);
  }

  Widget _fin(VoidCallback retour) {
    final c = context.c, recu = texte(_recu['receipt']), avec = _etape == _Etape.recu;
    return Ecran(
        key: const ValueKey(_Etape.recu),
        ecart: 16,
        barre: Barre(tr('Vote enregistré'), retour: retour),
        pied: [
          if (avec)
            Bouton(tr('Copier mon reçu'), genre: Genre.secondaire, action: () async {
              await Clipboard.setData(ClipboardData(text: recu));
              if (mounted) dire(context, tr('Reçu copié'));
            }),
          Bouton(tr('Voir l’urne'), action: retour),
        ],
        enfants: [
          EtatVide(
              icone: 'check',
              ton: Ton.ok,
              titre: tr('A voté !'),
              texte: avec ? tr('Personne ne peut savoir pour qui vous avez voté. Notez votre reçu : il permet de retrouver votre bulletin dans l’urne.') : tr('Votre vote est bien enregistré, mais la connexion a coupé avant l’arrivée du reçu. Votre vote compte ; seul le reçu manque.')),
          if (avec) ...[
            Bloc(accent: true, enfants: [
              Text(recu, textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: Textes.matricule.copyWith(fontSize: 20, height: 28 / 20, color: c.ink)),
              Text(tr('Bulletin n° {n}', {'n': nombre(_recu['seq'])}), textAlign: TextAlign.center, style: Textes.caption.copyWith(color: c.ink3)),
            ]),
            Text(tr('Ce reçu n’est affiché qu’ici : il n’est ni gardé sur le téléphone, ni relié à votre compte.'), textAlign: TextAlign.center, style: Textes.caption.copyWith(color: c.ink3)),
          ],
        ]);
  }
}
