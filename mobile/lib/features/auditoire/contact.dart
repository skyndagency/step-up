import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/fichiers.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/lecture.dart';
import '../../core/session.dart';
import '../../core/telephone.dart';
import '../../design/composants.dart';
import '../../design/fichiers_ui.dart';
import '../../design/formulaire.dart';
import '../../design/jetons.dart';
import '../../design/portrait.dart';
import '../../design/theme.dart';
import 'auditoire.dart';

/// Tête de l'auditoire : la promotion, puis le visage du CP et de son adjoint, avec leur matricule et de quoi les joindre.
class TeteAuditoire extends ConsumerWidget {
  const TeteAuditoire(this.m, this.a, {super.key});
  final MonAuditoire m;
  final Adhesion a;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    Future<void> ouvrir(Widget w) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => w));
    Widget un(Contact? p, Role r) => Expanded(
        child: p == null
            ? Visage(photo: '', nom: '', fonction: r.nom, actions: [Text(a.role == Role.chef ? tr('À désigner dans « Staff du CP »') : tr('Pas encore désigné'), textAlign: TextAlign.center, style: Textes.caption.copyWith(color: c.ink3))])
            : Visage(photo: p.photo, nom: p.nom, fonction: r.nom, matricule: p.matricule, enLigne: p.enLigne, accent: r == Role.chef, actions: [
                if (p.moi) Bouton(tr('Ma fiche'), petit: true, icone: 'pen', genre: Genre.secondaire, action: () => ouvrir(const EcranFiche())) else ...[
                  Bouton(tr('Écrire'), petit: true, icone: 'mail', action: () => ouvrir(EcranEcrire(p, adjoint: r == Role.adjoint))),
                  if (p.telephone.isNotEmpty)
                    FittedBox(fit: BoxFit.scaleDown, child: Lien(sens(telephone(p.telephone)), action: () async {
                      final ok = await ouvrirDehors(appel(p.telephone));
                      if (!ok && context.mounted) dire(context, tr('Aucune application ne peut ouvrir ce lien.'));
                    })),
                ],
              ]));
    return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(borderRadius: rayon, border: Border.all(color: c.lineStrong), gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [c.wash, c.surface])),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 6, children: [
          Text(a.universite, style: Textes.caption.copyWith(color: c.ink2)),
          Text(a.nom, style: Textes.titleLg.copyWith(color: c.ink)),
          Text([m.annee, tr('{n} membre(s)', {'n': a.membres}), if (a.role == Role.adjoint) tr('Vous êtes CP adjoint')].join(' · '), style: Textes.caption.copyWith(color: c.ink2)),
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [un(a.cp, Role.chef), un(a.cpa, Role.adjoint)]),
        ]));
  }
}

/// Écrire à son CP ou à l'adjoint : le nom et le matricule accompagnent le message.
class EcranEcrire extends ConsumerStatefulWidget {
  const EcranEcrire(this.p, {super.key, required this.adjoint});
  final Contact p;
  final bool adjoint;
  @override
  ConsumerState<EcranEcrire> createState() => _EcranEcrireState();
}

class _EcranEcrireState extends ConsumerState<EcranEcrire> {
  final _objet = TextEditingController(), _texte = TextEditingController();
  bool _envoi = false;
  String? _erreur;
  @override
  void dispose() {
    _objet.dispose();
    _texte.dispose();
    super.dispose();
  }

  Future<void> _envoyer() async {
    if (_texte.text.trim().isEmpty) return setState(() => _erreur = tr('Écrivez votre message.'));
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      await ref.read(apiProvider).post('/auditoires/ecrire/', {'subject': _objet.text.trim(), 'text': _texte.text.trim(), if (widget.adjoint) 'a': 'adjoint'});
    } catch (e) {
      if (mounted) {
        setState(() {
          _envoi = false;
          _erreur = messageErreur(e);
        });
      }
      return;
    }
    if (!mounted) return;
    dire(context, tr('Message envoyé. La réponse arrivera dans vos messages.'));
    fermer(context);
  }

  @override
  Widget build(BuildContext context) => EcranFormulaire(
          titre: widget.adjoint ? tr('Écrire au CP adjoint') : tr('Écrire au CP'),
          modifie: () => _texte.text.trim().isNotEmpty,
          envoi: _envoi,
          erreur: _erreur,
          boutons: [Bouton(tr('Envoyer'), icone: 'send', action: _envoyer)],
          enfants: [
            Visage(photo: widget.p.photo, nom: widget.p.nom, fonction: widget.adjoint ? Role.adjoint.nom : Role.chef.nom, matricule: widget.p.matricule, enLigne: widget.p.enLigne),
            Champ(tr('Objet'), controle: _objet, facultatif: true, max: 120, capitales: TextCapitalization.sentences),
            Champ(tr('Message'), controle: _texte, lignes: 6, max: 2000, action: TextInputAction.newline, capitales: TextCapitalization.sentences, aide: tr('Votre nom et votre matricule accompagnent le message.')),
          ]);
}

/// Le CP ou son adjoint : sa photo et son numéro, vus par les membres de l'auditoire.
class EcranFiche extends ConsumerStatefulWidget {
  const EcranFiche({super.key});
  @override
  ConsumerState<EcranFiche> createState() => _EcranFicheState();
}

class _EcranFicheState extends ConsumerState<EcranFiche> {
  bool _occupe = false;

  Future<void> _faire(Future<dynamic> Function() f, String fait) async {
    if (_occupe) return;
    setState(() => _occupe = true);
    try {
      await f();
      if (mounted) dire(context, fait);
      if (mounted) await ref.refresh(auditoireProvider.future).then<void>((_) {});
    } catch (e) {
      if (mounted) dire(context, messageErreur(e));
    }
    if (mounted) setState(() => _occupe = false);
  }

  Future<void> _photo() async {
    try {
      final f = await demanderFichier(context, titre: tr('Ma photo'), pdf: false, cote: 1000);
      if (f != null && mounted) await _faire(() => ref.read(apiProvider).televerser('/auditoires/contact/', f, champ: 'photo'), tr('Photo enregistrée.'));
    } on ErreurFichier catch (e) {
      if (mounted) dire(context, tr(e.message));
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(auditoireProvider).value?.adhesion, p = a == null ? null : [a.cp, a.cpa].nonNulls.where((x) => x.moi).firstOrNull, api = ref.read(apiProvider);
    return AbsorbPointer(
        absorbing: _occupe,
        child: Ecran(barre: Barre(tr('Ma photo et mon numéro'), retour: () => Navigator.pop(context)), ecart: 16, enfants: [
          if (_occupe) const LinearProgressIndicator(minHeight: 2),
          Text(tr('Vos camarades vous reconnaissent et savent comment vous joindre. Seuls les membres de l’auditoire voient cette fiche.'), style: context.corps.copyWith(color: context.c.ink2)),
          if (p != null) ...[
            Visage(photo: p.photo, nom: p.nom, fonction: a!.role.nom, matricule: p.matricule, taille: 140, accent: true),
            Bouton(p.photo.isEmpty ? tr('Ajouter une photo') : tr('Changer la photo'), icone: 'image', action: _photo),
            if (p.photo.isNotEmpty) Bouton(tr('Retirer la photo'), genre: Genre.discret, action: () => _faire(() => api.post('/auditoires/contact/', {'retirer': true}), tr('Photo retirée.'))),
            Coche(tr('Montrer mon numéro de téléphone'), valeur: a.telVisible, change: (v) => _faire(() => api.post('/auditoires/contact/', {'tel_visible': v}), v ? tr('Votre numéro est visible.') : tr('Votre numéro est masqué.'))),
          ],
        ]));
  }
}
