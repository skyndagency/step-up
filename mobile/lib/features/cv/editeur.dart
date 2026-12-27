import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../core/api.dart';
import '../../core/fichiers.dart';
import '../../core/sauvegarde.dart';
import 'cadrage.dart';
import 'cv.dart';

enum TypeChamp { texte, long, mois, oui, niveau, langue, lien }

typedef ChampCv = ({String cle, String nom, TypeChamp type});
typedef Rubrique = ({String titre, String ajouter, List<ChampCv> champs});

/// Rubriques du CV, dans le format du site (cvcore.jsx, SECTIONS). Les textes français servent de clés de traduction.
/// Le premier champ donne son titre à une entrée ; le deuxième, son détail.
const Map<String, Rubrique> rubriques = {
  'experience': (titre: 'Expériences professionnelles et stages', ajouter: 'Ajouter une expérience', champs: [
    (cle: 'role', nom: 'Poste', type: TypeChamp.texte),
    (cle: 'company', nom: 'Entreprise ou organisation', type: TypeChamp.texte),
    (cle: 'city', nom: 'Ville', type: TypeChamp.texte),
    (cle: 'start', nom: 'Début', type: TypeChamp.mois),
    (cle: 'current', nom: 'Poste actuel', type: TypeChamp.oui),
    (cle: 'end', nom: 'Fin', type: TypeChamp.mois),
    (cle: 'description', nom: 'Missions et résultats', type: TypeChamp.long),
  ]),
  'education': (titre: 'Parcours académique', ajouter: 'Ajouter une formation', champs: [
    (cle: 'diploma', nom: 'Diplôme ou formation', type: TypeChamp.texte),
    (cle: 'school', nom: 'Établissement', type: TypeChamp.texte),
    (cle: 'city', nom: 'Ville', type: TypeChamp.texte),
    (cle: 'start', nom: 'Début', type: TypeChamp.mois),
    (cle: 'current', nom: 'En cours', type: TypeChamp.oui),
    (cle: 'end', nom: 'Fin', type: TypeChamp.mois),
    (cle: 'description', nom: 'Description', type: TypeChamp.long),
  ]),
  'skills': (titre: 'Compétences', ajouter: 'Ajouter une compétence', champs: [(cle: 'name', nom: 'Compétence', type: TypeChamp.texte), (cle: 'level', nom: 'Niveau', type: TypeChamp.niveau)]),
  'languages': (titre: 'Langues', ajouter: 'Ajouter une langue', champs: [(cle: 'name', nom: 'Langue', type: TypeChamp.texte), (cle: 'level', nom: 'Niveau', type: TypeChamp.langue)]),
  'projects': (titre: 'Projets et publications', ajouter: 'Ajouter un projet', champs: [
    (cle: 'title', nom: 'Titre', type: TypeChamp.texte),
    (cle: 'link', nom: 'Lien', type: TypeChamp.lien),
    (cle: 'date', nom: 'Date', type: TypeChamp.mois),
    (cle: 'description', nom: 'Description', type: TypeChamp.long),
  ]),
  'references': (titre: 'Références', ajouter: 'Ajouter une référence', champs: [
    (cle: 'name', nom: 'Nom', type: TypeChamp.texte),
    (cle: 'role', nom: 'Fonction', type: TypeChamp.texte),
    (cle: 'company', nom: 'Organisation', type: TypeChamp.texte),
    (cle: 'contact', nom: 'Contact (e-mail ou téléphone)', type: TypeChamp.texte),
  ]),
};
const niveauxLangue = ['Langue maternelle', 'C2 · Bilingue', 'C1 · Avancé', 'B2 · Intermédiaire supérieur', 'B1 · Intermédiaire', 'A2 · Élémentaire', 'A1 · Débutant'];
const modelesCv = {'classique': 'Classique académique', 'moderne': 'Moderne corporate', 'minimal': 'Minimaliste'};
const couleursCv = ['#533afd', '#0e2a47', '#1f7ae0', '#0f7b4f', '#b4232c', '#7a3fb8', '#b7791f', '#334155'];

/// Contenu copié dans une version (services.py, CONTENT).
const contenuCv = ['template', 'color', 'photo_frame', 'passport_photo_url', 'passport_crop_data', 'show_passport_photo', 'personal', 'sections'];

/// Champs décidés par le serveur, repris après chaque réponse.
const _duServeur = ['slug', 'is_public', 'updated_at', 'badge'];

T copie<T>(T x) => jsonDecode(jsonEncode(x)) as T;

/// Vrai si une entrée contient autre chose que ses réglages (même règle que le site) : une entrée vide n'est jamais imprimée.
bool entreeRemplie(Map e) => e.entries.any((x) => !const ['id', 'visible', 'current', 'level'].contains(x.key) && '${x.value ?? ''}'.trim().isNotEmpty);

/// CV en cours de modification. Le contenu reste la réponse du serveur, champs inconnus compris.
class EditeurCv extends ChangeNotifier {
  EditeurCv(this._api, Json cv, {int? compte, Duration delai = const Duration(milliseconds: 1200)}) : _session = _api.session, _cle = '${compte}_cv', cv = copie(cv) {
    _normaliser();
    sauvegarde = Sauvegarde(_enregistrer, delai: delai);
  }

  final Api _api;
  Json cv;
  late final Sauvegarde sauvegarde;
  bool _version = false, _fini = false;
  final int _session;
  final String _cle;

  /// Expérience d'une proposition dont la réponse s'est perdue : le serveur l'a peut-être déjà ajoutée.
  Json? _enDoute;

  Json get perso => cv['personal'] as Json;
  List<Json> get sections => (cv['sections'] as List).cast<Json>();
  Json section(String cle) => sections.firstWhere((s) => s['key'] == cle);
  List<Json> entrees(String cle) => (section(cle)['items'] as List).cast<Json>();
  List<Json> get versions => [for (final v in cv['versions'] as List) if (v is Map) v.cast<String, dynamic>()];
  Cadrage? get cadrage => Cadrage.lire(cv['passport_crop_data']);
  int get numero => (cv['version'] as num?)?.toInt() ?? 0;

  /// Complète un CV ancien ou incomplet, sans rien retirer.
  void _normaliser() {
    if (cv['personal'] is! Map) cv['personal'] = <String, dynamic>{};
    if (cv['versions'] is! List) cv['versions'] = <dynamic>[];
    final s = [for (final x in cv['sections'] is List ? cv['sections'] as List : const []) if (x is Map) x.cast<String, dynamic>()];
    for (final k in rubriques.keys) {
      if (!s.any((x) => x['key'] == k)) s.add({'key': k, 'visible': true, 'items': <dynamic>[]});
    }
    for (final x in s) {
      x['items'] = <dynamic>[for (final i in x['items'] is List ? x['items'] as List : const []) if (i is Map) i.cast<String, dynamic>()..['id'] ??= nouvelId()];
    }
    cv['sections'] = <dynamic>[...s];
  }

  static final _hasard = math.Random();
  static String nouvelId() => 'i${List.generate(7, (_) => _hasard.nextInt(36).toRadixString(36)).join()}';

  void _dire() {
    if (!_fini) notifyListeners();
  }

  void modifier(void Function(Json cv) f) {
    f(cv);
    _dire();
    sauvegarde.modifier();
  }

  Future<void> _enregistrer() async {
    if (_api.session != _session) throw const ErreurApi('Session terminée.', code: 401);
    if (_enDoute case final e?) {
      final s = lireCv(await _api.get('/cv/me/')), l = [for (final x in (s['sections'] as List? ?? const []).cast<Map>()) if (x['key'] == 'experience') ...(x['items'] as List? ?? const [])];
      if (l.any((x) => (x as Map)['id'] == e['id'])) _ajouterExperience(e);
      _enDoute = null;
    }
    final avecVersion = _version;
    _version = false;
    try {
      final d = await _api.put('/cv/me/', {'cv': copie(cv), 'manual': avecVersion});
      _reprendre(lireCv(d));
    } catch (_) {
      _version = _version || avecVersion;
      await garderSecours();
      rethrow;
    }
    await _api.coffre.ecrireSecours(_cle, null);
  }

  /// Garde sur le téléphone, chiffré, ce que le serveur n'a pas encore reçu.
  Future<void> garderSecours() => _api.coffre.ecrireSecours(_cle, jsonEncode({'base': cv['updated_at'], 'cv': cv}));

  /// Reprend une saisie restée sur le téléphone, si le CV n'a pas changé ailleurs entre-temps. Vrai si elle est reprise.
  Future<bool> reprendreSecours() async {
    final t = await _api.coffre.lireSecours(_cle);
    if (t == null || _fini || sauvegarde.compteur > 0) return false;
    final s = jsonDecode(t) as Json;
    if (s['base'] != cv['updated_at']) {
      await _api.coffre.ecrireSecours(_cle, null);
      return false;
    }
    final serveur = {for (final k in _duServeur) if (cv.containsKey(k)) k: cv[k]};
    cv = {...s['cv'] as Json, ...serveur};
    _normaliser();
    _dire();
    sauvegarde.modifier();
    return true;
  }

  /// Garde la saisie locale et reprend seulement ce que le serveur décide.
  void _reprendre(Json s) {
    for (final k in _duServeur) {
      if (s.containsKey(k)) cv[k] = s[k];
    }
    _dire();
  }

  /// Avant une action du serveur : tout ce qui est saisi doit y être.
  Future<void> _aJour() async {
    if (!await sauvegarde.vider()) throw ErreurApi(sauvegarde.erreur ?? 'La demande n’a pas abouti.');
  }

  /// Relit le CV (modifié sur le site entre-temps), sauf si une saisie attend.
  Future<void> relire() async {
    if (sauvegarde.enAttente) return;
    final n = sauvegarde.compteur, d = lireCv(await _api.get('/cv/me/'));
    if (sauvegarde.enAttente || sauvegarde.compteur != n || _fini) return;
    cv = copie(d);
    _normaliser();
    _dire();
  }

  void poserEntree(String cle, Json e) => modifier((_) {
        final l = section(cle)['items'] as List, i = l.indexWhere((x) => (x as Map)['id'] == e['id']);
        i < 0 ? l.add(copie(e)) : l[i] = copie(e);
      });
  void retirerEntree(String cle, String id) => modifier((_) => (section(cle)['items'] as List).removeWhere((x) => (x as Map)['id'] == id));

  /// Déplace d'un rang ([pas] : -1 ou 1).
  void deplacerEntree(String cle, String id, int pas) => modifier((_) => _deplacer(section(cle)['items'] as List, (x) => x['id'] == id, pas));
  void deplacerSection(String cle, int pas) => modifier((c) => _deplacer(c['sections'] as List, (x) => x['key'] == cle, pas));
  static void _deplacer(List l, bool Function(Map) est, int pas) {
    final i = l.indexWhere((x) => est(x as Map)), j = i + pas;
    if (i < 0 || j < 0 || j >= l.length) return;
    l.insert(j, l.removeAt(i));
  }

  /// Envoie une photo déjà préparée et cadrée, puis la place sur le CV.
  Future<void> poserPhoto(ImagePrete p, Cadrage k) async {
    // Le serveur efface une photo qu'aucun CV n'utilise : pas d'enregistrement entre son envoi et son ajout.
    await sauvegarde.exclusif(() async {
      final d = await _api.televerser('/cv/me/photo/', Fichier('photo.jpg', p.octets, 'image/jpeg'), champ: 'photo') as Json;
      modifier((c) => c
        ..['passport_photo_url'] = d['url']
        ..['passport_crop_data'] = k.json()
        ..['show_passport_photo'] = true);
    });
    await _aJour();
  }

  void retirerPhoto() => modifier((c) => c
    ..['passport_photo_url'] = null
    ..['passport_crop_data'] = null);

  /// Crée une version (10 gardées, comme sur le site).
  Future<void> creerVersion() async {
    _ajouterVersion();
    await _aJour();
  }

  void _ajouterVersion() {
    final n = numero + 1;
    modifier((c) => c
      ..['version'] = n
      ..['versions'] = [
        {'version': n, 'saved_at': DateTime.now().toUtc().toIso8601String(), for (final k in contenuCv) k: copie(c[k])},
        ...c['versions'] as List,
      ].take(10).toList());
    _version = true;
  }

  /// Reprend le contenu d'une version ; l'état actuel est d'abord gardé comme version, s'il ne l'est pas déjà.
  Future<void> restaurer(Json v) async {
    final ancienne = copie(v);
    String contenu(Json x) => jsonEncode({for (final k in contenuCv) k: x[k]});
    if (!versions.any((x) => contenu(x) == contenu(cv))) _ajouterVersion();
    modifier((c) {
      for (final k in contenuCv) {
        c[k] = ancienne[k];
      }
      _normaliser();
    });
    await creerVersion();
  }

  Future<void> rendrePublic(bool oui) async {
    // Pour le rendre privé, on n'attend rien : un enregistrement refusé ne doit pas le laisser public.
    if (oui) await _aJour();
    _reprendre(lireCv(await _api.post('/cv/me/visibilite/', {'is_public': oui})));
  }

  Future<void> changerAdresse(String adresse) async => _reprendre(lireCv(await _api.post('/cv/me/adresse/', {'slug': adresse})));

  Future<List<Json>> propositions() async => (((await _api.get('/cv/propositions/')) as Map)['proposals'] as List? ?? const []).cast<Json>();

  /// Répond à une proposition. Acceptée : l'entrée préparée par la Coordination passe en tête des expériences, une seule fois.
  Future<void> repondre(Json p, {required bool oui}) async {
    await _aJour();
    final e = (p['item'] as Map).cast<String, dynamic>();
    final Json d;
    try {
      d = await _api.post('/cv/propositions/${p['id']}/', {'accept': oui}) as Json;
    } on ErreurApi {
      // La réponse a pu se perdre après l'ajout : on vérifiera sur le serveur avant le prochain enregistrement.
      if (oui) {
        _enDoute = e;
        sauvegarde.modifier();
      }
      rethrow;
    }
    if (!oui) return;
    _ajouterExperience(e);
    _reprendre(lireCv(d));
    // Une saisie partie pendant la réponse a pu écraser l'ajout sur le serveur : on renvoie l'ensemble.
    sauvegarde.modifier();
  }

  void _ajouterExperience(Json e) {
    final l = section('experience')['items'] as List;
    if (!l.any((x) => (x as Map)['id'] == e['id'])) l.insert(0, copie(e));
    _dire();
  }

  @override
  void dispose() {
    _fini = true;
    sauvegarde.dispose();
    super.dispose();
  }
}
