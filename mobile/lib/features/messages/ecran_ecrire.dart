import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/envoi.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/reference.dart';
import '../../core/reseau.dart';
import '../../core/session.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'file_envoi.dart';
import 'messages.dart';

/// Écrire un message ou répondre. [a] : adresse → nom.
class EcranEcrire extends ConsumerStatefulWidget {
  const EcranEcrire({super.key, this.a = const {}, this.sujet = ''});
  final Map<String, String> a;
  final String sujet;
  @override
  ConsumerState<EcranEcrire> createState() => _EcranEcrireState();
}

class _EcranEcrireState extends ConsumerState<EcranEcrire> {
  late final Map<String, String> _a = {...widget.a};
  late final _sujet = TextEditingController(text: String.fromCharCodes(widget.sujet.runes.take(200)));
  final _corps = TextEditingController();
  String? _erreurA, _erreurCorps, _erreur;
  bool _envoi = false;
  @override
  void dispose() {
    _sujet.dispose();
    _corps.dispose();
    super.dispose();
  }

  void _ajouter(Choix x) {
    final v = x.valeur.trim();
    setState(() {
      _erreurA = !adresseValide(v) ? tr('Adresse e-mail invalide.') : _a.length >= 20 ? tr('20 destinataires au plus.') : null;
      if (_erreurA == null) _a[v] = x.nom == v ? '' : x.nom;
    });
  }

  Future<void> _envoyer() async {
    setState(() {
      _erreur = null;
      _erreurA = _a.isEmpty ? tr('Choisissez un destinataire.') : null;
      _erreurCorps = _corps.text.trim().isEmpty ? tr('Écrivez votre message.') : null;
    });
    if (_erreurA != null || _erreurCorps != null || _envoi) return;
    final sujet = _sujet.text.trim().isEmpty ? tr('Sans objet') : _sujet.text.trim(), corps = _corps.text.trim();
    final api = ref.read(apiProvider), moi = ref.read(moiProvider)?.email ?? '', file = ref.read(fileMessagesProvider.notifier);
    final Set<int> avant;
    Future<Messagerie> relire() async => Messagerie(await api.get('/messages/sync/') as Json, moi);
    // Sans réseau : le message attend sur le téléphone et part tout seul au retour de la connexion.
    Future<void> attendre({Set<int>? avant}) async {
      await file.ajouter({..._a}, sujet, corps, avant: avant);
      if (!mounted) return;
      dire(context, tr('Pas de réseau : votre message partira tout seul au retour de la connexion.'));
      fermer(context);
    }

    setState(() => _envoi = true);
    if (ref.read(reseauProvider).coupe) return attendre();
    try {
      avant = {for (final m in (await relire()).tous) m.id};
    } on ErreurApi catch (e) {
      if (e.injoignable) return attendre();
      if (mounted) {
        setState(() {
          _envoi = false;
          _erreur = messageErreur(e);
        });
      }
      return;
    }
    try {
      await api.post('/messages/', {'to': _a.keys.toList(), 'subject': sujet, 'body': corps});
    } on ErreurApi catch (e) {
      // Sans réponse : le message est peut-être parti. On le cherche dans les envoyés avant de proposer un second envoi.
      var parti = false;
      if (incertain(e)) {
        try {
          parti = dejaParti(await relire(), avant, _a.keys, sujet, corps);
        } on ErreurApi {
          // Toujours pas de réponse : le message est gardé, et cherché dans les envoyés avant de repartir.
          return attendre(avant: avant);
        }
      }
      if (!parti) {
        if (mounted) {
          setState(() {
            _envoi = false;
            _erreur = messageErreur(e);
          });
        }
        return;
      }
    }
    if (!mounted) return;
    ref.invalidate(messagesProvider);
    dire(context, tr('Message envoyé.'));
    fermer(context);
  }

  Future<void> _quitter() async {
    if (_envoi) return;
    if (_corps.text.trim().isNotEmpty && !await confirmer(context, titre: tr('Abandonner ce message ?'), texte: tr('Le texte écrit sera perdu.'), oui: tr('Abandonner'), danger: true)) return;
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, contacts = ref.watch(messagesProvider).value?.contacts ?? const {};
    return PopScope(
        canPop: false,
        onPopInvokedWithResult: (sorti, _) {
          if (!sorti) _quitter();
        },
        child: AbsorbPointer(
            absorbing: _envoi,
            child: Ecran(
            ecart: 16,
            barre: Barre(tr('Nouveau message'), retour: _quitter),
            pied: [if (_erreur != null) Alerte(_erreur!, ton: Ton.erreur), Bouton(tr('Envoyer'), icone: 'send', action: _envoyer)],
            enfants: [
              ChampListe(tr('Destinataire'), valeur: '', indice: _a.isEmpty ? tr('Choisir ou saisir une adresse e-mail') : tr('Ajouter une autre personne'), choix: [for (final x in contacts.entries) if (!_a.containsKey(x.key)) Choix(x.key, x.value.isEmpty ? x.key : x.value, detail: x.value.isEmpty ? '' : x.key)], libre: true, change: _ajouter, erreur: _erreurA),
              for (final x in _a.entries)
                Row(children: [
                  Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (x.value.isNotEmpty) Text(x.value, style: Textes.bodyStrong.copyWith(color: c.ink)),
                    Text(x.key, textDirection: TextDirection.ltr, style: context.corps.copyWith(color: c.ink2)),
                  ])),
                  BoutonIcone('x', libelle: tr('Retirer {x}', {'x': isole(x.value.isEmpty ? x.key : x.value)}), action: () => setState(() => _a.remove(x.key))),
                ]),
              Champ(tr('Objet'), controle: _sujet, facultatif: true, max: 200, capitales: TextCapitalization.sentences),
              Champ(tr('Message'), controle: _corps, lignes: 8, max: 20000, action: TextInputAction.newline, capitales: TextCapitalization.sentences, erreur: _erreurCorps),
            ])));
  }
}
