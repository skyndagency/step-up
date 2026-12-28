import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../core/langue.dart';
import '../../core/reference.dart';
import '../../core/telephone.dart';
import '../../design/composants.dart';
import '../../design/jetons.dart';
import '../../design/theme.dart';
import 'saisie.dart';

/// Sections du formulaire, communes à l'inscription, à la fin d'inscription et à la correction.
/// [maj] redessine l'écran après une saisie.
abstract class _Section extends ConsumerWidget {
  const _Section(this.s, this.maj, {super.key});
  final Saisie s;
  final VoidCallback maj;

  /// L'erreur d'un champ disparaît dès qu'on le corrige.
  void efface(String champ) {
    if (s.erreurs.remove(champ) != null) maj();
  }

  void pose(String champ, VoidCallback f) {
    f();
    s.erreurs.remove(champ);
    maj();
  }

  Widget colonne(List<Widget> enfants) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: enfants);

  Widget texte(String champ, String libelle, TextEditingController c, {bool facultatif = false, List<String>? remplissage, TextInputType? clavier, TextCapitalization capitales = TextCapitalization.none, bool telephone = false, String? aide, TextInputAction action = TextInputAction.next}) =>
      Champ(libelle, key: s.cle(champ), controle: c, erreur: s.erreurs[champ], facultatif: facultatif, remplissage: remplissage, clavier: clavier, capitales: capitales, telephone: telephone, aide: aide, action: action, change: (_) => efface(champ));
}

class SectionIdentite extends _Section {
  const SectionIdentite(super.s, super.maj, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => colonne([
        texte('last_name', tr('Nom'), s.nom, remplissage: const [AutofillHints.familyName], capitales: TextCapitalization.words),
        texte('postnom', tr('Postnom'), s.postnom, facultatif: true, remplissage: const [AutofillHints.middleName], capitales: TextCapitalization.words),
        texte('first_name', tr('Prénom'), s.prenom, remplissage: const [AutofillHints.givenName], capitales: TextCapitalization.words, action: TextInputAction.done),
      ]);
}

class SectionContact extends _Section {
  const SectionContact(super.s, super.maj, {super.key, this.avecEmail = false});
  final bool avecEmail;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(referenceProvider).value;
    if (r == null) return const Squelette(hauteur: 280);
    return colonne([
      if (avecEmail) texte('email', tr('E-mail'), s.email, clavier: TextInputType.emailAddress, remplissage: const [AutofillHints.email]),
      if (s.telCongolais)
        texte('telephone', tr('Téléphone'), s.telCd, facultatif: true, telephone: true, remplissage: const [AutofillHints.telephoneNumber], action: TextInputAction.done)
      else
        texte('telephone', tr('Téléphone'), s.telInter, facultatif: true, clavier: TextInputType.phone, remplissage: const [AutofillHints.telephoneNumber], aide: tr('Avec l’indicatif du pays, par exemple +33.'), action: TextInputAction.done),
      ChampListe(tr('Pays'), key: s.cle('pays'), valeur: r.nomPays(s.pays), choix: r.pays, erreur: s.erreurs['pays'], change: (x) => pose('pays', () => s.choisirPays(x.valeur))),
      ChampListe(tr('Ville'), key: s.cle('ville'), valeur: s.ville, choix: [for (final v in r.villes[s.pays] ?? const <String>[]) Choix(v, v)], libre: true, indice: tr('Rechercher ou saisir une ville…'), erreur: s.erreurs['ville'], change: (x) => pose('ville', () => s.ville = x.valeur)),
    ]);
  }
}

class SectionEtudes extends _Section {
  const SectionEtudes(super.s, super.maj, {super.key, this.avecVacation = true});
  final bool avecVacation;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(referenceProvider).value;
    if (r == null) return const Squelette(hauteur: 280);
    return colonne([
      ChampListe(tr('Université ou institut'), key: s.cle('universite'), valeur: s.universite, choix: r.universites, libre: true, recherche: tr('Rechercher par nom ou par sigle'), indice: tr('Rechercher'), erreur: s.erreurs['universite'], change: (x) => pose('universite', () => s.universite = x.valeur)),
      ChampListe(tr('Niveau'), key: s.cle('niveau'), valeur: r.nomNiveau(s.niveau), choix: r.niveaux, erreur: s.erreurs['niveau'], change: (x) => pose('niveau', () => s.niveau = x.valeur)),
      ChampListe(tr('Filière'), key: s.cle('filiere'), valeur: s.filiere, choix: r.filieres, libre: true, indice: tr('Choisir ou écrire'), erreur: s.erreurs['filiere'], change: (x) => pose('filiere', () => s.filiere = x.valeur)),
      if (avecVacation) ChoixSegments(key: s.cle('vacation'), libelle: tr('Vacation'), options: {'jour': tr('Jour'), 'soir': tr('Soir')}, valeur: s.vacation, erreur: s.erreurs['vacation'], change: (v) => pose('vacation', () => s.vacation = v)),
    ]);
  }
}

class SectionMotDePasse extends _Section {
  const SectionMotDePasse(super.s, super.maj, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return colonne([
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
        Champ(tr('Mot de passe'), key: s.cle('password'), controle: s.mdp, secret: true, erreur: s.erreurs['password'], remplissage: const [AutofillHints.newPassword], change: (_) => pose('password', () {})),
        ReglesMotDePasse(s.mdp.text),
      ]),
      Champ(tr('Confirmer le mot de passe'), key: s.cle('password_confirm'), controle: s.mdp2, secret: true, erreur: s.erreurs['password_confirm'], remplissage: const [AutofillHints.newPassword], action: TextInputAction.done, change: (_) => efface('password_confirm')),
      SectionConditions(s, maj),
    ]);
  }
}

/// Règles du mot de passe, cochées pendant la saisie.
class ReglesMotDePasse extends StatelessWidget {
  const ReglesMotDePasse(this.saisi, {super.key});
  final String saisi;
  @override
  Widget build(BuildContext context) {
    final (longueur, lettre, chiffre) = reglesMotDePasse(saisi);
    return Wrap(spacing: 16, runSpacing: 4, children: [_Regle(tr('8 caractères'), longueur), _Regle(tr('une lettre'), lettre), _Regle(tr('un chiffre'), chiffre)]);
  }
}

class _Regle extends StatelessWidget {
  const _Regle(this.texte, this.ok);
  final String texte;
  final bool ok;
  @override
  Widget build(BuildContext context) {
    final c = context.c, ton = ok ? c.ok : c.ink3;
    return MergeSemantics(
        child: Semantics(
            checked: ok,
            child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
              SizedBox.square(dimension: 16, child: ok ? Icone('check', taille: 16, couleur: ton) : Center(child: Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: ton))))),
              Flexible(child: Text(texte, style: Textes.caption.copyWith(color: ton))),
            ])));
  }
}

class SectionConditions extends _Section {
  const SectionConditions(super.s, super.maj, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = s.erreurs['accept_terms'];
    return Column(key: s.cle('accept_terms'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Coche(tr('J’accepte les conditions d’utilisation.'), valeur: s.conditions, change: (v) => pose('accept_terms', () => s.conditions = v)),
      if (e != null) Semantics(liveRegion: true, child: Text(e, style: Textes.caption.copyWith(color: context.c.err))),
      Wrap(spacing: 12, children: [
        Lien(tr('Lire les conditions'), action: () => ouvrirDehors(Uri.parse('$siteUrl/conditions.html'))),
        Lien(tr('Confidentialité'), action: () => ouvrirDehors(Uri.parse('$siteUrl/confidentialite.html'))),
      ]),
    ]);
  }
}
