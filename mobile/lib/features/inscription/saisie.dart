import 'package:flutter/widgets.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/langue.dart';
import '../../core/modeles.dart';

final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$'), _international = RegExp(r'^\+[1-9]\d{6,14}$');

/// Même contrôle que le site (store.js, validEmail).
bool emailValide(String s) => _email.hasMatch(s.trim());

/// Règles du mot de passe : longueur, lettre, chiffre (backend/accounts/validators.py).
(bool, bool, bool) reglesMotDePasse(String s) => (s.length >= 8, s.contains(RegExp('[A-Za-z]')), s.contains(RegExp(r'\d')));

/// Tout ce qui est saisi à l'inscription, avec les erreurs par champ (noms du serveur).
class Saisie {
  Saisie([Utilisateur? u])
      : nom = TextEditingController(text: u?.nom),
        postnom = TextEditingController(text: u?.postnom),
        prenom = TextEditingController(text: u?.prenom),
        pays = u == null || u.pays.isEmpty ? 'CD' : u.pays,
        // Comme sur le site : Kinshasa par défaut, à changer si besoin.
        ville = u == null || u.ville.isEmpty && (u.pays.isEmpty || u.pays == 'CD') ? 'Kinshasa' : u.ville,
        universite = u?.universite ?? '',
        niveau = u?.niveau ?? '',
        filiere = u?.filiere ?? '',
        vacation = u?.vacation ?? '' {
    final t = u?.telephone.trim() ?? '';
    _telEtranger = t.startsWith('+') && !t.startsWith('+243');
    if (telCongolais) {
      telCd.text = telephone(t).replaceFirst('+243 ', '');
    } else {
      telInter.text = t;
    }
  }

  final TextEditingController nom, postnom, prenom;
  final email = TextEditingController(), telCd = TextEditingController(), telInter = TextEditingController(), mdp = TextEditingController(), mdp2 = TextEditingController();
  String pays, ville, universite, niveau, filiere, vacation;
  bool conditions = false;

  /// Numéro étranger déjà enregistré : gardé au format international même si le pays est le Congo.
  late final bool _telEtranger;
  bool get telCongolais => pays == 'CD' && !_telEtranger;

  /// Nom du serveur → message affiché sous le champ.
  final erreurs = <String, String>{};
  final _cles = <String, GlobalKey>{};
  GlobalKey cle(String champ) => _cles.putIfAbsent(champ, GlobalKey.new);

  void choisirPays(String iso) {
    if (iso == pays) return;
    final avant = telCongolais;
    pays = iso;
    ville = '';
    erreurs
      ..remove('pays')
      ..remove('ville')
      ..remove('telephone');
    // Le numéro suit d'un format à l'autre.
    if (avant && !telCongolais && telInter.text.isEmpty && telCd.text.isNotEmpty) telInter.text = '+243 ${telCd.text}';
    if (!avant && telCongolais && _inter.startsWith('+243')) telCd.text = telephone(_inter).replaceFirst('+243 ', '');
  }

  String get _inter => telInter.text.replaceAll(RegExp(r'[^\d+]'), '').replaceFirst(RegExp('^00'), '+');

  /// « +243820111222 », ou vide.
  String get numero {
    if (!telCongolais) return _inter;
    final d = chiffresCd(telCd.text);
    return d.isEmpty ? '' : '+243$d';
  }

  void _long(Map<String, String> e, String champ, String v, int max) {
    if (v.trim().length > max) e[champ] = tr('Texte trop long : {n} caractères maximum.', {'n': max});
  }

  Map<String, String> controlerIdentite() {
    final e = <String, String>{};
    _long(e, 'last_name', nom.text, 150);
    _long(e, 'postnom', postnom.text, 80);
    _long(e, 'first_name', prenom.text, 150);
    if (nom.text.trim().isEmpty) e['last_name'] = tr('Indiquez votre nom.');
    if (prenom.text.trim().isEmpty) e['first_name'] = tr('Indiquez votre prénom.');
    return e;
  }

  Map<String, String> controlerContact({bool avecEmail = false}) {
    final e = <String, String>{}, n = numero;
    if (avecEmail && !emailValide(email.text)) e['email'] = tr('Adresse e-mail invalide.');
    if (n.isNotEmpty) {
      if (n.startsWith('+243') && n.length != 13) {
        e['telephone'] = tr('Numéro incomplet : 9 chiffres après +243.');
      } else if (!_international.hasMatch(n)) {
        e['telephone'] = tr('Écrivez le numéro avec l’indicatif du pays, par exemple +33 6 12 34 56 78.');
      }
    }
    if (pays.isEmpty) e['pays'] = tr('Choisissez un pays.');
    _long(e, 'ville', ville, 80);
    if (ville.trim().isEmpty) e['ville'] = tr('Indiquez une ville.');
    return e;
  }

  Map<String, String> controlerEtudes({bool avecVacation = true}) {
    final e = <String, String>{};
    _long(e, 'universite', universite, 160);
    _long(e, 'filiere', filiere, 120);
    if (universite.trim().isEmpty) e['universite'] = tr('Choisissez votre université.');
    if (niveau.isEmpty) e['niveau'] = tr('Choisissez votre niveau.');
    if (filiere.trim().isEmpty) e['filiere'] = tr('Indiquez votre filière.');
    if (avecVacation && vacation.isEmpty) e['vacation'] = tr('Choisissez votre vacation : jour ou soir.');
    return e;
  }

  Map<String, String> controlerMotDePasse() {
    final e = <String, String>{};
    final (a, b, c) = reglesMotDePasse(mdp.text);
    if (!(a && b && c)) e['password'] = tr('Mot de passe : 8 caractères minimum, avec une lettre et un chiffre.');
    if (mdp.text != mdp2.text) e['password_confirm'] = tr('Les mots de passe ne correspondent pas.');
    return {...e, ...controlerConditions()};
  }

  Map<String, String> controlerConditions() => {if (!conditions) 'accept_terms': tr('Acceptez les conditions d’utilisation.')};

  /// Remplace les erreurs affichées. Vrai si tout est bon.
  bool retenir(Map<String, String> e) {
    erreurs
      ..clear()
      ..addAll(e);
    return e.isEmpty;
  }

  /// Range les erreurs du serveur sous leurs champs ([connus]) ; renvoie le message général s'il en reste un.
  String? recevoir(ErreurApi x, Iterable<String> connus) {
    final e = {for (final MapEntry(:key, :value) in x.champs.entries) if (connus.contains(key)) key: tr(value)};
    retenir(e);
    if (e.isEmpty) return tr(x.message);
    final reste = x.champs.entries.where((c) => !connus.contains(c.key)).firstOrNull;
    return reste == null ? null : tr(reste.value);
  }

  /// Amène à l'écran le premier champ en erreur.
  void montrerErreur() => WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final MapEntry(:key, :value) in _cles.entries) {
          final c = value.currentContext;
          if (erreurs.containsKey(key) && c != null && c.mounted) {
            Scrollable.ensureVisible(c, alignment: .1);
            return;
          }
        }
      });

  /// Champs communs à l'inscription, à la fin d'inscription et à la correction.
  Json champs({bool avecVacation = true}) => {
        'first_name': prenom.text.trim(),
        'last_name': nom.text.trim(),
        'postnom': postnom.text.trim(),
        'telephone': numero,
        'pays': pays,
        'ville': ville.trim(),
        'universite': universite.trim(),
        'niveau': niveau,
        'filiere': filiere.trim(),
        if (avecVacation) 'vacation': vacation,
      };

  void effacerMotDePasse() {
    mdp.clear();
    mdp2.clear();
  }

  void liberer() {
    effacerMotDePasse();
    for (final c in [nom, postnom, prenom, email, telCd, telInter, mdp, mdp2]) {
      c.dispose();
    }
  }
}
