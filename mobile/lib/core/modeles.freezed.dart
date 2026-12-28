// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'modeles.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$Utilisateur {

 int get id; String get email;@JsonKey(name: 'first_name') String get prenom;@JsonKey(name: 'last_name') String get nom; String get postnom; String get role; String get telephone; String get pays; String get ville; String get organisation; String get adresse; String get universite; String get niveau; String get filiere; String get vacation;@JsonKey(name: 'profile_completed') bool get profilComplet;/// attente | validee | refusee
 String get inscription;@JsonKey(name: 'inscription_note') String get inscriptionNote; String? get matricule;@JsonKey(name: 'matricule_label') String get matriculeAffiche;@JsonKey(name: 'cohort_mention') String get mention;@JsonKey(name: 'cp_validated_at') DateTime? get confirmeParCp;@JsonKey(name: 'team_of') int? get membreDe;/// Faux : compte ouvert avec Google, sans mot de passe.
@JsonKey(name: 'has_password') bool get aUnMotDePasse;/// Équipe : fonction, tâches attribuées et tâches retirées par l'administration (backend/accounts/team.py).
 String get fonction;@JsonKey(name: 'tasks', fromJson: _listeTaches) List<String> get taches;@JsonKey(name: 'disabled_tasks', fromJson: _listeTaches) List<String> get tachesRetirees;
/// Create a copy of Utilisateur
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$UtilisateurCopyWith<Utilisateur> get copyWith => _$UtilisateurCopyWithImpl<Utilisateur>(this as Utilisateur, _$identity);

  /// Serializes this Utilisateur to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Utilisateur;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Utilisateur&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.email, _this.email) || other.email == _this.email)&&(identical(other.prenom, _this.prenom) || other.prenom == _this.prenom)&&(identical(other.nom, _this.nom) || other.nom == _this.nom)&&(identical(other.postnom, _this.postnom) || other.postnom == _this.postnom)&&(identical(other.role, _this.role) || other.role == _this.role)&&(identical(other.telephone, _this.telephone) || other.telephone == _this.telephone)&&(identical(other.pays, _this.pays) || other.pays == _this.pays)&&(identical(other.ville, _this.ville) || other.ville == _this.ville)&&(identical(other.organisation, _this.organisation) || other.organisation == _this.organisation)&&(identical(other.adresse, _this.adresse) || other.adresse == _this.adresse)&&(identical(other.universite, _this.universite) || other.universite == _this.universite)&&(identical(other.niveau, _this.niveau) || other.niveau == _this.niveau)&&(identical(other.filiere, _this.filiere) || other.filiere == _this.filiere)&&(identical(other.vacation, _this.vacation) || other.vacation == _this.vacation)&&(identical(other.profilComplet, _this.profilComplet) || other.profilComplet == _this.profilComplet)&&(identical(other.inscription, _this.inscription) || other.inscription == _this.inscription)&&(identical(other.inscriptionNote, _this.inscriptionNote) || other.inscriptionNote == _this.inscriptionNote)&&(identical(other.matricule, _this.matricule) || other.matricule == _this.matricule)&&(identical(other.matriculeAffiche, _this.matriculeAffiche) || other.matriculeAffiche == _this.matriculeAffiche)&&(identical(other.mention, _this.mention) || other.mention == _this.mention)&&(identical(other.confirmeParCp, _this.confirmeParCp) || other.confirmeParCp == _this.confirmeParCp)&&(identical(other.membreDe, _this.membreDe) || other.membreDe == _this.membreDe)&&(identical(other.aUnMotDePasse, _this.aUnMotDePasse) || other.aUnMotDePasse == _this.aUnMotDePasse)&&(identical(other.fonction, _this.fonction) || other.fonction == _this.fonction)&&const DeepCollectionEquality().equals(other.taches, _this.taches)&&const DeepCollectionEquality().equals(other.tachesRetirees, _this.tachesRetirees));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Utilisateur;
  return Object.hashAll([runtimeType,_this.id,_this.email,_this.prenom,_this.nom,_this.postnom,_this.role,_this.telephone,_this.pays,_this.ville,_this.organisation,_this.adresse,_this.universite,_this.niveau,_this.filiere,_this.vacation,_this.profilComplet,_this.inscription,_this.inscriptionNote,_this.matricule,_this.matriculeAffiche,_this.mention,_this.confirmeParCp,_this.membreDe,_this.aUnMotDePasse,_this.fonction,const DeepCollectionEquality().hash(_this.taches),const DeepCollectionEquality().hash(_this.tachesRetirees)]);
}

@override
String toString() {
  final _this = this as Utilisateur;
  return 'Utilisateur(id: ${_this.id}, email: ${_this.email}, prenom: ${_this.prenom}, nom: ${_this.nom}, postnom: ${_this.postnom}, role: ${_this.role}, telephone: ${_this.telephone}, pays: ${_this.pays}, ville: ${_this.ville}, organisation: ${_this.organisation}, adresse: ${_this.adresse}, universite: ${_this.universite}, niveau: ${_this.niveau}, filiere: ${_this.filiere}, vacation: ${_this.vacation}, profilComplet: ${_this.profilComplet}, inscription: ${_this.inscription}, inscriptionNote: ${_this.inscriptionNote}, matricule: ${_this.matricule}, matriculeAffiche: ${_this.matriculeAffiche}, mention: ${_this.mention}, confirmeParCp: ${_this.confirmeParCp}, membreDe: ${_this.membreDe}, aUnMotDePasse: ${_this.aUnMotDePasse}, fonction: ${_this.fonction}, taches: ${_this.taches}, tachesRetirees: ${_this.tachesRetirees})';
}


}

/// @nodoc
abstract mixin class $UtilisateurCopyWith<$Res>  {
  factory $UtilisateurCopyWith(Utilisateur value, $Res Function(Utilisateur) _then) = _$UtilisateurCopyWithImpl;
@useResult
$Res call({
 int id, String email,@JsonKey(name: 'first_name') String prenom,@JsonKey(name: 'last_name') String nom, String postnom, String role, String telephone, String pays, String ville, String organisation, String adresse, String universite, String niveau, String filiere, String vacation,@JsonKey(name: 'profile_completed') bool profilComplet, String inscription,@JsonKey(name: 'inscription_note') String inscriptionNote, String? matricule,@JsonKey(name: 'matricule_label') String matriculeAffiche,@JsonKey(name: 'cohort_mention') String mention,@JsonKey(name: 'cp_validated_at') DateTime? confirmeParCp,@JsonKey(name: 'team_of') int? membreDe,@JsonKey(name: 'has_password') bool aUnMotDePasse, String fonction,@JsonKey(name: 'tasks', fromJson: _listeTaches) List<String> taches,@JsonKey(name: 'disabled_tasks', fromJson: _listeTaches) List<String> tachesRetirees
});




}
/// @nodoc
class _$UtilisateurCopyWithImpl<$Res>
    implements $UtilisateurCopyWith<$Res> {
  _$UtilisateurCopyWithImpl(this._self, this._then);

  final Utilisateur _self;
  final $Res Function(Utilisateur) _then;

/// Create a copy of Utilisateur
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? email = null,Object? prenom = null,Object? nom = null,Object? postnom = null,Object? role = null,Object? telephone = null,Object? pays = null,Object? ville = null,Object? organisation = null,Object? adresse = null,Object? universite = null,Object? niveau = null,Object? filiere = null,Object? vacation = null,Object? profilComplet = null,Object? inscription = null,Object? inscriptionNote = null,Object? matricule = freezed,Object? matriculeAffiche = null,Object? mention = null,Object? confirmeParCp = freezed,Object? membreDe = freezed,Object? aUnMotDePasse = null,Object? fonction = null,Object? taches = null,Object? tachesRetirees = null,}) {
  return _then(Utilisateur(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,email: null == email ? _self.email : email // ignore: cast_nullable_to_non_nullable
as String,prenom: null == prenom ? _self.prenom : prenom // ignore: cast_nullable_to_non_nullable
as String,nom: null == nom ? _self.nom : nom // ignore: cast_nullable_to_non_nullable
as String,postnom: null == postnom ? _self.postnom : postnom // ignore: cast_nullable_to_non_nullable
as String,role: null == role ? _self.role : role // ignore: cast_nullable_to_non_nullable
as String,telephone: null == telephone ? _self.telephone : telephone // ignore: cast_nullable_to_non_nullable
as String,pays: null == pays ? _self.pays : pays // ignore: cast_nullable_to_non_nullable
as String,ville: null == ville ? _self.ville : ville // ignore: cast_nullable_to_non_nullable
as String,organisation: null == organisation ? _self.organisation : organisation // ignore: cast_nullable_to_non_nullable
as String,adresse: null == adresse ? _self.adresse : adresse // ignore: cast_nullable_to_non_nullable
as String,universite: null == universite ? _self.universite : universite // ignore: cast_nullable_to_non_nullable
as String,niveau: null == niveau ? _self.niveau : niveau // ignore: cast_nullable_to_non_nullable
as String,filiere: null == filiere ? _self.filiere : filiere // ignore: cast_nullable_to_non_nullable
as String,vacation: null == vacation ? _self.vacation : vacation // ignore: cast_nullable_to_non_nullable
as String,profilComplet: null == profilComplet ? _self.profilComplet : profilComplet // ignore: cast_nullable_to_non_nullable
as bool,inscription: null == inscription ? _self.inscription : inscription // ignore: cast_nullable_to_non_nullable
as String,inscriptionNote: null == inscriptionNote ? _self.inscriptionNote : inscriptionNote // ignore: cast_nullable_to_non_nullable
as String,matricule: freezed == matricule ? _self.matricule : matricule // ignore: cast_nullable_to_non_nullable
as String?,matriculeAffiche: null == matriculeAffiche ? _self.matriculeAffiche : matriculeAffiche // ignore: cast_nullable_to_non_nullable
as String,mention: null == mention ? _self.mention : mention // ignore: cast_nullable_to_non_nullable
as String,confirmeParCp: freezed == confirmeParCp ? _self.confirmeParCp : confirmeParCp // ignore: cast_nullable_to_non_nullable
as DateTime?,membreDe: freezed == membreDe ? _self.membreDe : membreDe // ignore: cast_nullable_to_non_nullable
as int?,aUnMotDePasse: null == aUnMotDePasse ? _self.aUnMotDePasse : aUnMotDePasse // ignore: cast_nullable_to_non_nullable
as bool,fonction: null == fonction ? _self.fonction : fonction // ignore: cast_nullable_to_non_nullable
as String,taches: null == taches ? _self.taches : taches // ignore: cast_nullable_to_non_nullable
as List<String>,tachesRetirees: null == tachesRetirees ? _self.tachesRetirees : tachesRetirees // ignore: cast_nullable_to_non_nullable
as List<String>,
  ));
}

}


/// Adds pattern-matching-related methods to [Utilisateur].
extension UtilisateurPatterns on Utilisateur {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Utilisateur value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Utilisateur() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Utilisateur value)  $default,){
final _that = this;
switch (_that) {
case _Utilisateur():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Utilisateur value)?  $default,){
final _that = this;
switch (_that) {
case _Utilisateur() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int id,  String email, @JsonKey(name: 'first_name')  String prenom, @JsonKey(name: 'last_name')  String nom,  String postnom,  String role,  String telephone,  String pays,  String ville,  String organisation,  String adresse,  String universite,  String niveau,  String filiere,  String vacation, @JsonKey(name: 'profile_completed')  bool profilComplet,  String inscription, @JsonKey(name: 'inscription_note')  String inscriptionNote,  String? matricule, @JsonKey(name: 'matricule_label')  String matriculeAffiche, @JsonKey(name: 'cohort_mention')  String mention, @JsonKey(name: 'cp_validated_at')  DateTime? confirmeParCp, @JsonKey(name: 'team_of')  int? membreDe, @JsonKey(name: 'has_password')  bool aUnMotDePasse,  String fonction, @JsonKey(name: 'tasks', fromJson: _listeTaches)  List<String> taches, @JsonKey(name: 'disabled_tasks', fromJson: _listeTaches)  List<String> tachesRetirees)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Utilisateur() when $default != null:
return $default(_that.id,_that.email,_that.prenom,_that.nom,_that.postnom,_that.role,_that.telephone,_that.pays,_that.ville,_that.organisation,_that.adresse,_that.universite,_that.niveau,_that.filiere,_that.vacation,_that.profilComplet,_that.inscription,_that.inscriptionNote,_that.matricule,_that.matriculeAffiche,_that.mention,_that.confirmeParCp,_that.membreDe,_that.aUnMotDePasse,_that.fonction,_that.taches,_that.tachesRetirees);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int id,  String email, @JsonKey(name: 'first_name')  String prenom, @JsonKey(name: 'last_name')  String nom,  String postnom,  String role,  String telephone,  String pays,  String ville,  String organisation,  String adresse,  String universite,  String niveau,  String filiere,  String vacation, @JsonKey(name: 'profile_completed')  bool profilComplet,  String inscription, @JsonKey(name: 'inscription_note')  String inscriptionNote,  String? matricule, @JsonKey(name: 'matricule_label')  String matriculeAffiche, @JsonKey(name: 'cohort_mention')  String mention, @JsonKey(name: 'cp_validated_at')  DateTime? confirmeParCp, @JsonKey(name: 'team_of')  int? membreDe, @JsonKey(name: 'has_password')  bool aUnMotDePasse,  String fonction, @JsonKey(name: 'tasks', fromJson: _listeTaches)  List<String> taches, @JsonKey(name: 'disabled_tasks', fromJson: _listeTaches)  List<String> tachesRetirees)  $default,) {final _that = this;
switch (_that) {
case _Utilisateur():
return $default(_that.id,_that.email,_that.prenom,_that.nom,_that.postnom,_that.role,_that.telephone,_that.pays,_that.ville,_that.organisation,_that.adresse,_that.universite,_that.niveau,_that.filiere,_that.vacation,_that.profilComplet,_that.inscription,_that.inscriptionNote,_that.matricule,_that.matriculeAffiche,_that.mention,_that.confirmeParCp,_that.membreDe,_that.aUnMotDePasse,_that.fonction,_that.taches,_that.tachesRetirees);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int id,  String email, @JsonKey(name: 'first_name')  String prenom, @JsonKey(name: 'last_name')  String nom,  String postnom,  String role,  String telephone,  String pays,  String ville,  String organisation,  String adresse,  String universite,  String niveau,  String filiere,  String vacation, @JsonKey(name: 'profile_completed')  bool profilComplet,  String inscription, @JsonKey(name: 'inscription_note')  String inscriptionNote,  String? matricule, @JsonKey(name: 'matricule_label')  String matriculeAffiche, @JsonKey(name: 'cohort_mention')  String mention, @JsonKey(name: 'cp_validated_at')  DateTime? confirmeParCp, @JsonKey(name: 'team_of')  int? membreDe, @JsonKey(name: 'has_password')  bool aUnMotDePasse,  String fonction, @JsonKey(name: 'tasks', fromJson: _listeTaches)  List<String> taches, @JsonKey(name: 'disabled_tasks', fromJson: _listeTaches)  List<String> tachesRetirees)?  $default,) {final _that = this;
switch (_that) {
case _Utilisateur() when $default != null:
return $default(_that.id,_that.email,_that.prenom,_that.nom,_that.postnom,_that.role,_that.telephone,_that.pays,_that.ville,_that.organisation,_that.adresse,_that.universite,_that.niveau,_that.filiere,_that.vacation,_that.profilComplet,_that.inscription,_that.inscriptionNote,_that.matricule,_that.matriculeAffiche,_that.mention,_that.confirmeParCp,_that.membreDe,_that.aUnMotDePasse,_that.fonction,_that.taches,_that.tachesRetirees);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _Utilisateur extends Utilisateur {
  const _Utilisateur({required this.id, this.email = '', @JsonKey(name: 'first_name') this.prenom = '', @JsonKey(name: 'last_name') this.nom = '', this.postnom = '', this.role = '', this.telephone = '', this.pays = '', this.ville = '', this.organisation = '', this.adresse = '', this.universite = '', this.niveau = '', this.filiere = '', this.vacation = '', @JsonKey(name: 'profile_completed') this.profilComplet = true, this.inscription = '', @JsonKey(name: 'inscription_note') this.inscriptionNote = '', this.matricule, @JsonKey(name: 'matricule_label') this.matriculeAffiche = '', @JsonKey(name: 'cohort_mention') this.mention = '', @JsonKey(name: 'cp_validated_at') this.confirmeParCp, @JsonKey(name: 'team_of') this.membreDe, @JsonKey(name: 'has_password') this.aUnMotDePasse = true, this.fonction = '', @JsonKey(name: 'tasks', fromJson: _listeTaches)  List<String> taches = const [], @JsonKey(name: 'disabled_tasks', fromJson: _listeTaches)  List<String> tachesRetirees = const []}): _taches = taches,_tachesRetirees = tachesRetirees,super._();
  factory _Utilisateur.fromJson(Map<String, dynamic> json) => _$UtilisateurFromJson(json);

@override final  int id;
@override@JsonKey() final  String email;
@override@JsonKey(name: 'first_name') final  String prenom;
@override@JsonKey(name: 'last_name') final  String nom;
@override@JsonKey() final  String postnom;
@override@JsonKey() final  String role;
@override@JsonKey() final  String telephone;
@override@JsonKey() final  String pays;
@override@JsonKey() final  String ville;
@override@JsonKey() final  String organisation;
@override@JsonKey() final  String adresse;
@override@JsonKey() final  String universite;
@override@JsonKey() final  String niveau;
@override@JsonKey() final  String filiere;
@override@JsonKey() final  String vacation;
@override@JsonKey(name: 'profile_completed') final  bool profilComplet;
/// attente | validee | refusee
@override@JsonKey() final  String inscription;
@override@JsonKey(name: 'inscription_note') final  String inscriptionNote;
@override final  String? matricule;
@override@JsonKey(name: 'matricule_label') final  String matriculeAffiche;
@override@JsonKey(name: 'cohort_mention') final  String mention;
@override@JsonKey(name: 'cp_validated_at') final  DateTime? confirmeParCp;
@override@JsonKey(name: 'team_of') final  int? membreDe;
/// Faux : compte ouvert avec Google, sans mot de passe.
@override@JsonKey(name: 'has_password') final  bool aUnMotDePasse;
/// Équipe : fonction, tâches attribuées et tâches retirées par l'administration (backend/accounts/team.py).
@override@JsonKey() final  String fonction;
 final  List<String> _taches;
@override@JsonKey(name: 'tasks', fromJson: _listeTaches) List<String> get taches {
  if (_taches is EqualUnmodifiableListView) return _taches;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_taches);
}

 final  List<String> _tachesRetirees;
@override@JsonKey(name: 'disabled_tasks', fromJson: _listeTaches) List<String> get tachesRetirees {
  if (_tachesRetirees is EqualUnmodifiableListView) return _tachesRetirees;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_tachesRetirees);
}


/// Create a copy of Utilisateur
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$UtilisateurCopyWith<_Utilisateur> get copyWith => __$UtilisateurCopyWithImpl<_Utilisateur>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$UtilisateurToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Utilisateur&&(identical(other.id, id) || other.id == id)&&(identical(other.email, email) || other.email == email)&&(identical(other.prenom, prenom) || other.prenom == prenom)&&(identical(other.nom, nom) || other.nom == nom)&&(identical(other.postnom, postnom) || other.postnom == postnom)&&(identical(other.role, role) || other.role == role)&&(identical(other.telephone, telephone) || other.telephone == telephone)&&(identical(other.pays, pays) || other.pays == pays)&&(identical(other.ville, ville) || other.ville == ville)&&(identical(other.organisation, organisation) || other.organisation == organisation)&&(identical(other.adresse, adresse) || other.adresse == adresse)&&(identical(other.universite, universite) || other.universite == universite)&&(identical(other.niveau, niveau) || other.niveau == niveau)&&(identical(other.filiere, filiere) || other.filiere == filiere)&&(identical(other.vacation, vacation) || other.vacation == vacation)&&(identical(other.profilComplet, profilComplet) || other.profilComplet == profilComplet)&&(identical(other.inscription, inscription) || other.inscription == inscription)&&(identical(other.inscriptionNote, inscriptionNote) || other.inscriptionNote == inscriptionNote)&&(identical(other.matricule, matricule) || other.matricule == matricule)&&(identical(other.matriculeAffiche, matriculeAffiche) || other.matriculeAffiche == matriculeAffiche)&&(identical(other.mention, mention) || other.mention == mention)&&(identical(other.confirmeParCp, confirmeParCp) || other.confirmeParCp == confirmeParCp)&&(identical(other.membreDe, membreDe) || other.membreDe == membreDe)&&(identical(other.aUnMotDePasse, aUnMotDePasse) || other.aUnMotDePasse == aUnMotDePasse)&&(identical(other.fonction, fonction) || other.fonction == fonction)&&const DeepCollectionEquality().equals(other.taches, _taches)&&const DeepCollectionEquality().equals(other.tachesRetirees, _tachesRetirees));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hashAll([runtimeType,id,email,prenom,nom,postnom,role,telephone,pays,ville,organisation,adresse,universite,niveau,filiere,vacation,profilComplet,inscription,inscriptionNote,matricule,matriculeAffiche,mention,confirmeParCp,membreDe,aUnMotDePasse,fonction,const DeepCollectionEquality().hash(_taches),const DeepCollectionEquality().hash(_tachesRetirees)]);
}

@override
String toString() {
    return 'Utilisateur(id: $id, email: $email, prenom: $prenom, nom: $nom, postnom: $postnom, role: $role, telephone: $telephone, pays: $pays, ville: $ville, organisation: $organisation, adresse: $adresse, universite: $universite, niveau: $niveau, filiere: $filiere, vacation: $vacation, profilComplet: $profilComplet, inscription: $inscription, inscriptionNote: $inscriptionNote, matricule: $matricule, matriculeAffiche: $matriculeAffiche, mention: $mention, confirmeParCp: $confirmeParCp, membreDe: $membreDe, aUnMotDePasse: $aUnMotDePasse, fonction: $fonction, taches: $taches, tachesRetirees: $tachesRetirees)';
}


}

/// @nodoc
abstract mixin class _$UtilisateurCopyWith<$Res> implements $UtilisateurCopyWith<$Res> {
  factory _$UtilisateurCopyWith(_Utilisateur value, $Res Function(_Utilisateur) _then) = __$UtilisateurCopyWithImpl;
@override @useResult
$Res call({
 int id, String email,@JsonKey(name: 'first_name') String prenom,@JsonKey(name: 'last_name') String nom, String postnom, String role, String telephone, String pays, String ville, String organisation, String adresse, String universite, String niveau, String filiere, String vacation,@JsonKey(name: 'profile_completed') bool profilComplet, String inscription,@JsonKey(name: 'inscription_note') String inscriptionNote, String? matricule,@JsonKey(name: 'matricule_label') String matriculeAffiche,@JsonKey(name: 'cohort_mention') String mention,@JsonKey(name: 'cp_validated_at') DateTime? confirmeParCp,@JsonKey(name: 'team_of') int? membreDe,@JsonKey(name: 'has_password') bool aUnMotDePasse, String fonction,@JsonKey(name: 'tasks', fromJson: _listeTaches) List<String> taches,@JsonKey(name: 'disabled_tasks', fromJson: _listeTaches) List<String> tachesRetirees
});




}
/// @nodoc
class __$UtilisateurCopyWithImpl<$Res>
    implements _$UtilisateurCopyWith<$Res> {
  __$UtilisateurCopyWithImpl(this._self, this._then);

  final _Utilisateur _self;
  final $Res Function(_Utilisateur) _then;

/// Create a copy of Utilisateur
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? email = null,Object? prenom = null,Object? nom = null,Object? postnom = null,Object? role = null,Object? telephone = null,Object? pays = null,Object? ville = null,Object? organisation = null,Object? adresse = null,Object? universite = null,Object? niveau = null,Object? filiere = null,Object? vacation = null,Object? profilComplet = null,Object? inscription = null,Object? inscriptionNote = null,Object? matricule = freezed,Object? matriculeAffiche = null,Object? mention = null,Object? confirmeParCp = freezed,Object? membreDe = freezed,Object? aUnMotDePasse = null,Object? fonction = null,Object? taches = null,Object? tachesRetirees = null,}) {
  return _then(_Utilisateur(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,email: null == email ? _self.email : email // ignore: cast_nullable_to_non_nullable
as String,prenom: null == prenom ? _self.prenom : prenom // ignore: cast_nullable_to_non_nullable
as String,nom: null == nom ? _self.nom : nom // ignore: cast_nullable_to_non_nullable
as String,postnom: null == postnom ? _self.postnom : postnom // ignore: cast_nullable_to_non_nullable
as String,role: null == role ? _self.role : role // ignore: cast_nullable_to_non_nullable
as String,telephone: null == telephone ? _self.telephone : telephone // ignore: cast_nullable_to_non_nullable
as String,pays: null == pays ? _self.pays : pays // ignore: cast_nullable_to_non_nullable
as String,ville: null == ville ? _self.ville : ville // ignore: cast_nullable_to_non_nullable
as String,organisation: null == organisation ? _self.organisation : organisation // ignore: cast_nullable_to_non_nullable
as String,adresse: null == adresse ? _self.adresse : adresse // ignore: cast_nullable_to_non_nullable
as String,universite: null == universite ? _self.universite : universite // ignore: cast_nullable_to_non_nullable
as String,niveau: null == niveau ? _self.niveau : niveau // ignore: cast_nullable_to_non_nullable
as String,filiere: null == filiere ? _self.filiere : filiere // ignore: cast_nullable_to_non_nullable
as String,vacation: null == vacation ? _self.vacation : vacation // ignore: cast_nullable_to_non_nullable
as String,profilComplet: null == profilComplet ? _self.profilComplet : profilComplet // ignore: cast_nullable_to_non_nullable
as bool,inscription: null == inscription ? _self.inscription : inscription // ignore: cast_nullable_to_non_nullable
as String,inscriptionNote: null == inscriptionNote ? _self.inscriptionNote : inscriptionNote // ignore: cast_nullable_to_non_nullable
as String,matricule: freezed == matricule ? _self.matricule : matricule // ignore: cast_nullable_to_non_nullable
as String?,matriculeAffiche: null == matriculeAffiche ? _self.matriculeAffiche : matriculeAffiche // ignore: cast_nullable_to_non_nullable
as String,mention: null == mention ? _self.mention : mention // ignore: cast_nullable_to_non_nullable
as String,confirmeParCp: freezed == confirmeParCp ? _self.confirmeParCp : confirmeParCp // ignore: cast_nullable_to_non_nullable
as DateTime?,membreDe: freezed == membreDe ? _self.membreDe : membreDe // ignore: cast_nullable_to_non_nullable
as int?,aUnMotDePasse: null == aUnMotDePasse ? _self.aUnMotDePasse : aUnMotDePasse // ignore: cast_nullable_to_non_nullable
as bool,fonction: null == fonction ? _self.fonction : fonction // ignore: cast_nullable_to_non_nullable
as String,taches: null == taches ? _self._taches : taches // ignore: cast_nullable_to_non_nullable
as List<String>,tachesRetirees: null == tachesRetirees ? _self._tachesRetirees : tachesRetirees // ignore: cast_nullable_to_non_nullable
as List<String>,
  ));
}


}


/// @nodoc
mixin _$EtatCarte {

@JsonKey(name: 'step') String get etape; String get message;@JsonKey(name: 'card') CarteMembre? get carte;
/// Create a copy of EtatCarte
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$EtatCarteCopyWith<EtatCarte> get copyWith => _$EtatCarteCopyWithImpl<EtatCarte>(this as EtatCarte, _$identity);

  /// Serializes this EtatCarte to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as EtatCarte;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is EtatCarte&&(identical(other.etape, _this.etape) || other.etape == _this.etape)&&(identical(other.message, _this.message) || other.message == _this.message)&&(identical(other.carte, _this.carte) || other.carte == _this.carte));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as EtatCarte;
  return Object.hash(runtimeType,_this.etape,_this.message,_this.carte);
}

@override
String toString() {
  final _this = this as EtatCarte;
  return 'EtatCarte(etape: ${_this.etape}, message: ${_this.message}, carte: ${_this.carte})';
}


}

/// @nodoc
abstract mixin class $EtatCarteCopyWith<$Res>  {
  factory $EtatCarteCopyWith(EtatCarte value, $Res Function(EtatCarte) _then) = _$EtatCarteCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: 'step') String etape, String message,@JsonKey(name: 'card') CarteMembre? carte
});


$CarteMembreCopyWith<$Res>? get carte;

}
/// @nodoc
class _$EtatCarteCopyWithImpl<$Res>
    implements $EtatCarteCopyWith<$Res> {
  _$EtatCarteCopyWithImpl(this._self, this._then);

  final EtatCarte _self;
  final $Res Function(EtatCarte) _then;

/// Create a copy of EtatCarte
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? etape = null,Object? message = null,Object? carte = freezed,}) {
  return _then(EtatCarte(
etape: null == etape ? _self.etape : etape // ignore: cast_nullable_to_non_nullable
as String,message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,carte: freezed == carte ? _self.carte : carte // ignore: cast_nullable_to_non_nullable
as CarteMembre?,
  ));
}
/// Create a copy of EtatCarte
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$CarteMembreCopyWith<$Res>? get carte {
    if (_self.carte == null) {
    return null;
  }

  return $CarteMembreCopyWith<$Res>(_self.carte!, (value) {
    return _then(_self.copyWith(carte: value));
  });
}
}


/// Adds pattern-matching-related methods to [EtatCarte].
extension EtatCartePatterns on EtatCarte {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _EtatCarte value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _EtatCarte() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _EtatCarte value)  $default,){
final _that = this;
switch (_that) {
case _EtatCarte():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _EtatCarte value)?  $default,){
final _that = this;
switch (_that) {
case _EtatCarte() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: 'step')  String etape,  String message, @JsonKey(name: 'card')  CarteMembre? carte)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _EtatCarte() when $default != null:
return $default(_that.etape,_that.message,_that.carte);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: 'step')  String etape,  String message, @JsonKey(name: 'card')  CarteMembre? carte)  $default,) {final _that = this;
switch (_that) {
case _EtatCarte():
return $default(_that.etape,_that.message,_that.carte);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: 'step')  String etape,  String message, @JsonKey(name: 'card')  CarteMembre? carte)?  $default,) {final _that = this;
switch (_that) {
case _EtatCarte() when $default != null:
return $default(_that.etape,_that.message,_that.carte);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _EtatCarte implements EtatCarte {
  const _EtatCarte({@JsonKey(name: 'step') this.etape = '', this.message = '', @JsonKey(name: 'card') this.carte});
  factory _EtatCarte.fromJson(Map<String, dynamic> json) => _$EtatCarteFromJson(json);

@override@JsonKey(name: 'step') final  String etape;
@override@JsonKey() final  String message;
@override@JsonKey(name: 'card') final  CarteMembre? carte;

/// Create a copy of EtatCarte
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$EtatCarteCopyWith<_EtatCarte> get copyWith => __$EtatCarteCopyWithImpl<_EtatCarte>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$EtatCarteToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _EtatCarte&&(identical(other.etape, etape) || other.etape == etape)&&(identical(other.message, message) || other.message == message)&&(identical(other.carte, carte) || other.carte == carte));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,etape,message,carte);
}

@override
String toString() {
    return 'EtatCarte(etape: $etape, message: $message, carte: $carte)';
}


}

/// @nodoc
abstract mixin class _$EtatCarteCopyWith<$Res> implements $EtatCarteCopyWith<$Res> {
  factory _$EtatCarteCopyWith(_EtatCarte value, $Res Function(_EtatCarte) _then) = __$EtatCarteCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: 'step') String etape, String message,@JsonKey(name: 'card') CarteMembre? carte
});


@override $CarteMembreCopyWith<$Res>? get carte;

}
/// @nodoc
class __$EtatCarteCopyWithImpl<$Res>
    implements _$EtatCarteCopyWith<$Res> {
  __$EtatCarteCopyWithImpl(this._self, this._then);

  final _EtatCarte _self;
  final $Res Function(_EtatCarte) _then;

/// Create a copy of EtatCarte
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? etape = null,Object? message = null,Object? carte = freezed,}) {
  return _then(_EtatCarte(
etape: null == etape ? _self.etape : etape // ignore: cast_nullable_to_non_nullable
as String,message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,carte: freezed == carte ? _self.carte : carte // ignore: cast_nullable_to_non_nullable
as CarteMembre?,
  ));
}

/// Create a copy of EtatCarte
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$CarteMembreCopyWith<$Res>? get carte {
    if (_self.carte == null) {
    return null;
  }

  return $CarteMembreCopyWith<$Res>(_self.carte!, (value) {
    return _then(_self.copyWith(carte: value));
  });
}
}


/// @nodoc
mixin _$CarteMembre {

 String get nom; String get postnom; String get prenom;@JsonKey(name: 'university') String get universite; String get matricule;@JsonKey(name: 'matricule_label') String get matriculeAffiche;/// « C1 », « C2 »…
@JsonKey(name: 'cohort') String get cohorte;@JsonKey(name: 'issued_at') DateTime? get emiseLe;@JsonKey(name: 'paid') bool get payee;/// Photo passeport du CV : adresse signée du serveur (« /api/cv/photo/?t=… ») ou « data:image/… », et son cadrage.
 String? get photo;@JsonKey(name: 'crop') Map<String, dynamic>? get cadrage;@JsonKey(name: 'pay_code') String get codePaiement;@JsonKey(name: 'price') String get prix;@JsonKey(name: 'currency') String get devise;
/// Create a copy of CarteMembre
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CarteMembreCopyWith<CarteMembre> get copyWith => _$CarteMembreCopyWithImpl<CarteMembre>(this as CarteMembre, _$identity);

  /// Serializes this CarteMembre to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as CarteMembre;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CarteMembre&&(identical(other.nom, _this.nom) || other.nom == _this.nom)&&(identical(other.postnom, _this.postnom) || other.postnom == _this.postnom)&&(identical(other.prenom, _this.prenom) || other.prenom == _this.prenom)&&(identical(other.universite, _this.universite) || other.universite == _this.universite)&&(identical(other.matricule, _this.matricule) || other.matricule == _this.matricule)&&(identical(other.matriculeAffiche, _this.matriculeAffiche) || other.matriculeAffiche == _this.matriculeAffiche)&&(identical(other.cohorte, _this.cohorte) || other.cohorte == _this.cohorte)&&(identical(other.emiseLe, _this.emiseLe) || other.emiseLe == _this.emiseLe)&&(identical(other.payee, _this.payee) || other.payee == _this.payee)&&(identical(other.photo, _this.photo) || other.photo == _this.photo)&&const DeepCollectionEquality().equals(other.cadrage, _this.cadrage)&&(identical(other.codePaiement, _this.codePaiement) || other.codePaiement == _this.codePaiement)&&(identical(other.prix, _this.prix) || other.prix == _this.prix)&&(identical(other.devise, _this.devise) || other.devise == _this.devise));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as CarteMembre;
  return Object.hash(runtimeType,_this.nom,_this.postnom,_this.prenom,_this.universite,_this.matricule,_this.matriculeAffiche,_this.cohorte,_this.emiseLe,_this.payee,_this.photo,const DeepCollectionEquality().hash(_this.cadrage),_this.codePaiement,_this.prix,_this.devise);
}

@override
String toString() {
  final _this = this as CarteMembre;
  return 'CarteMembre(nom: ${_this.nom}, postnom: ${_this.postnom}, prenom: ${_this.prenom}, universite: ${_this.universite}, matricule: ${_this.matricule}, matriculeAffiche: ${_this.matriculeAffiche}, cohorte: ${_this.cohorte}, emiseLe: ${_this.emiseLe}, payee: ${_this.payee}, photo: ${_this.photo}, cadrage: ${_this.cadrage}, codePaiement: ${_this.codePaiement}, prix: ${_this.prix}, devise: ${_this.devise})';
}


}

/// @nodoc
abstract mixin class $CarteMembreCopyWith<$Res>  {
  factory $CarteMembreCopyWith(CarteMembre value, $Res Function(CarteMembre) _then) = _$CarteMembreCopyWithImpl;
@useResult
$Res call({
 String nom, String postnom, String prenom,@JsonKey(name: 'university') String universite, String matricule,@JsonKey(name: 'matricule_label') String matriculeAffiche,@JsonKey(name: 'cohort') String cohorte,@JsonKey(name: 'issued_at') DateTime? emiseLe,@JsonKey(name: 'paid') bool payee, String? photo,@JsonKey(name: 'crop') Map<String, dynamic>? cadrage,@JsonKey(name: 'pay_code') String codePaiement,@JsonKey(name: 'price') String prix,@JsonKey(name: 'currency') String devise
});




}
/// @nodoc
class _$CarteMembreCopyWithImpl<$Res>
    implements $CarteMembreCopyWith<$Res> {
  _$CarteMembreCopyWithImpl(this._self, this._then);

  final CarteMembre _self;
  final $Res Function(CarteMembre) _then;

/// Create a copy of CarteMembre
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? nom = null,Object? postnom = null,Object? prenom = null,Object? universite = null,Object? matricule = null,Object? matriculeAffiche = null,Object? cohorte = null,Object? emiseLe = freezed,Object? payee = null,Object? photo = freezed,Object? cadrage = freezed,Object? codePaiement = null,Object? prix = null,Object? devise = null,}) {
  return _then(CarteMembre(
nom: null == nom ? _self.nom : nom // ignore: cast_nullable_to_non_nullable
as String,postnom: null == postnom ? _self.postnom : postnom // ignore: cast_nullable_to_non_nullable
as String,prenom: null == prenom ? _self.prenom : prenom // ignore: cast_nullable_to_non_nullable
as String,universite: null == universite ? _self.universite : universite // ignore: cast_nullable_to_non_nullable
as String,matricule: null == matricule ? _self.matricule : matricule // ignore: cast_nullable_to_non_nullable
as String,matriculeAffiche: null == matriculeAffiche ? _self.matriculeAffiche : matriculeAffiche // ignore: cast_nullable_to_non_nullable
as String,cohorte: null == cohorte ? _self.cohorte : cohorte // ignore: cast_nullable_to_non_nullable
as String,emiseLe: freezed == emiseLe ? _self.emiseLe : emiseLe // ignore: cast_nullable_to_non_nullable
as DateTime?,payee: null == payee ? _self.payee : payee // ignore: cast_nullable_to_non_nullable
as bool,photo: freezed == photo ? _self.photo : photo // ignore: cast_nullable_to_non_nullable
as String?,cadrage: freezed == cadrage ? _self.cadrage : cadrage // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>?,codePaiement: null == codePaiement ? _self.codePaiement : codePaiement // ignore: cast_nullable_to_non_nullable
as String,prix: null == prix ? _self.prix : prix // ignore: cast_nullable_to_non_nullable
as String,devise: null == devise ? _self.devise : devise // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [CarteMembre].
extension CarteMembrePatterns on CarteMembre {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _CarteMembre value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _CarteMembre() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _CarteMembre value)  $default,){
final _that = this;
switch (_that) {
case _CarteMembre():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _CarteMembre value)?  $default,){
final _that = this;
switch (_that) {
case _CarteMembre() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String nom,  String postnom,  String prenom, @JsonKey(name: 'university')  String universite,  String matricule, @JsonKey(name: 'matricule_label')  String matriculeAffiche, @JsonKey(name: 'cohort')  String cohorte, @JsonKey(name: 'issued_at')  DateTime? emiseLe, @JsonKey(name: 'paid')  bool payee,  String? photo, @JsonKey(name: 'crop')  Map<String, dynamic>? cadrage, @JsonKey(name: 'pay_code')  String codePaiement, @JsonKey(name: 'price')  String prix, @JsonKey(name: 'currency')  String devise)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _CarteMembre() when $default != null:
return $default(_that.nom,_that.postnom,_that.prenom,_that.universite,_that.matricule,_that.matriculeAffiche,_that.cohorte,_that.emiseLe,_that.payee,_that.photo,_that.cadrage,_that.codePaiement,_that.prix,_that.devise);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String nom,  String postnom,  String prenom, @JsonKey(name: 'university')  String universite,  String matricule, @JsonKey(name: 'matricule_label')  String matriculeAffiche, @JsonKey(name: 'cohort')  String cohorte, @JsonKey(name: 'issued_at')  DateTime? emiseLe, @JsonKey(name: 'paid')  bool payee,  String? photo, @JsonKey(name: 'crop')  Map<String, dynamic>? cadrage, @JsonKey(name: 'pay_code')  String codePaiement, @JsonKey(name: 'price')  String prix, @JsonKey(name: 'currency')  String devise)  $default,) {final _that = this;
switch (_that) {
case _CarteMembre():
return $default(_that.nom,_that.postnom,_that.prenom,_that.universite,_that.matricule,_that.matriculeAffiche,_that.cohorte,_that.emiseLe,_that.payee,_that.photo,_that.cadrage,_that.codePaiement,_that.prix,_that.devise);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String nom,  String postnom,  String prenom, @JsonKey(name: 'university')  String universite,  String matricule, @JsonKey(name: 'matricule_label')  String matriculeAffiche, @JsonKey(name: 'cohort')  String cohorte, @JsonKey(name: 'issued_at')  DateTime? emiseLe, @JsonKey(name: 'paid')  bool payee,  String? photo, @JsonKey(name: 'crop')  Map<String, dynamic>? cadrage, @JsonKey(name: 'pay_code')  String codePaiement, @JsonKey(name: 'price')  String prix, @JsonKey(name: 'currency')  String devise)?  $default,) {final _that = this;
switch (_that) {
case _CarteMembre() when $default != null:
return $default(_that.nom,_that.postnom,_that.prenom,_that.universite,_that.matricule,_that.matriculeAffiche,_that.cohorte,_that.emiseLe,_that.payee,_that.photo,_that.cadrage,_that.codePaiement,_that.prix,_that.devise);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _CarteMembre implements CarteMembre {
  const _CarteMembre({this.nom = '', this.postnom = '', this.prenom = '', @JsonKey(name: 'university') this.universite = '', this.matricule = '', @JsonKey(name: 'matricule_label') this.matriculeAffiche = '', @JsonKey(name: 'cohort') this.cohorte = '', @JsonKey(name: 'issued_at') this.emiseLe, @JsonKey(name: 'paid') this.payee = false, this.photo, @JsonKey(name: 'crop')  Map<String, dynamic>? cadrage, @JsonKey(name: 'pay_code') this.codePaiement = '', @JsonKey(name: 'price') this.prix = '0', @JsonKey(name: 'currency') this.devise = 'CDF'}): _cadrage = cadrage;
  factory _CarteMembre.fromJson(Map<String, dynamic> json) => _$CarteMembreFromJson(json);

@override@JsonKey() final  String nom;
@override@JsonKey() final  String postnom;
@override@JsonKey() final  String prenom;
@override@JsonKey(name: 'university') final  String universite;
@override@JsonKey() final  String matricule;
@override@JsonKey(name: 'matricule_label') final  String matriculeAffiche;
/// « C1 », « C2 »…
@override@JsonKey(name: 'cohort') final  String cohorte;
@override@JsonKey(name: 'issued_at') final  DateTime? emiseLe;
@override@JsonKey(name: 'paid') final  bool payee;
/// Photo passeport du CV : adresse signée du serveur (« /api/cv/photo/?t=… ») ou « data:image/… », et son cadrage.
@override final  String? photo;
 final  Map<String, dynamic>? _cadrage;
@override@JsonKey(name: 'crop') Map<String, dynamic>? get cadrage {
  final value = _cadrage;
  if (value == null) return null;
  if (_cadrage is EqualUnmodifiableMapView) return _cadrage;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(value);
}

@override@JsonKey(name: 'pay_code') final  String codePaiement;
@override@JsonKey(name: 'price') final  String prix;
@override@JsonKey(name: 'currency') final  String devise;

/// Create a copy of CarteMembre
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CarteMembreCopyWith<_CarteMembre> get copyWith => __$CarteMembreCopyWithImpl<_CarteMembre>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$CarteMembreToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _CarteMembre&&(identical(other.nom, nom) || other.nom == nom)&&(identical(other.postnom, postnom) || other.postnom == postnom)&&(identical(other.prenom, prenom) || other.prenom == prenom)&&(identical(other.universite, universite) || other.universite == universite)&&(identical(other.matricule, matricule) || other.matricule == matricule)&&(identical(other.matriculeAffiche, matriculeAffiche) || other.matriculeAffiche == matriculeAffiche)&&(identical(other.cohorte, cohorte) || other.cohorte == cohorte)&&(identical(other.emiseLe, emiseLe) || other.emiseLe == emiseLe)&&(identical(other.payee, payee) || other.payee == payee)&&(identical(other.photo, photo) || other.photo == photo)&&const DeepCollectionEquality().equals(other.cadrage, _cadrage)&&(identical(other.codePaiement, codePaiement) || other.codePaiement == codePaiement)&&(identical(other.prix, prix) || other.prix == prix)&&(identical(other.devise, devise) || other.devise == devise));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,nom,postnom,prenom,universite,matricule,matriculeAffiche,cohorte,emiseLe,payee,photo,const DeepCollectionEquality().hash(_cadrage),codePaiement,prix,devise);
}

@override
String toString() {
    return 'CarteMembre(nom: $nom, postnom: $postnom, prenom: $prenom, universite: $universite, matricule: $matricule, matriculeAffiche: $matriculeAffiche, cohorte: $cohorte, emiseLe: $emiseLe, payee: $payee, photo: $photo, cadrage: $cadrage, codePaiement: $codePaiement, prix: $prix, devise: $devise)';
}


}

/// @nodoc
abstract mixin class _$CarteMembreCopyWith<$Res> implements $CarteMembreCopyWith<$Res> {
  factory _$CarteMembreCopyWith(_CarteMembre value, $Res Function(_CarteMembre) _then) = __$CarteMembreCopyWithImpl;
@override @useResult
$Res call({
 String nom, String postnom, String prenom,@JsonKey(name: 'university') String universite, String matricule,@JsonKey(name: 'matricule_label') String matriculeAffiche,@JsonKey(name: 'cohort') String cohorte,@JsonKey(name: 'issued_at') DateTime? emiseLe,@JsonKey(name: 'paid') bool payee, String? photo,@JsonKey(name: 'crop') Map<String, dynamic>? cadrage,@JsonKey(name: 'pay_code') String codePaiement,@JsonKey(name: 'price') String prix,@JsonKey(name: 'currency') String devise
});




}
/// @nodoc
class __$CarteMembreCopyWithImpl<$Res>
    implements _$CarteMembreCopyWith<$Res> {
  __$CarteMembreCopyWithImpl(this._self, this._then);

  final _CarteMembre _self;
  final $Res Function(_CarteMembre) _then;

/// Create a copy of CarteMembre
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? nom = null,Object? postnom = null,Object? prenom = null,Object? universite = null,Object? matricule = null,Object? matriculeAffiche = null,Object? cohorte = null,Object? emiseLe = freezed,Object? payee = null,Object? photo = freezed,Object? cadrage = freezed,Object? codePaiement = null,Object? prix = null,Object? devise = null,}) {
  return _then(_CarteMembre(
nom: null == nom ? _self.nom : nom // ignore: cast_nullable_to_non_nullable
as String,postnom: null == postnom ? _self.postnom : postnom // ignore: cast_nullable_to_non_nullable
as String,prenom: null == prenom ? _self.prenom : prenom // ignore: cast_nullable_to_non_nullable
as String,universite: null == universite ? _self.universite : universite // ignore: cast_nullable_to_non_nullable
as String,matricule: null == matricule ? _self.matricule : matricule // ignore: cast_nullable_to_non_nullable
as String,matriculeAffiche: null == matriculeAffiche ? _self.matriculeAffiche : matriculeAffiche // ignore: cast_nullable_to_non_nullable
as String,cohorte: null == cohorte ? _self.cohorte : cohorte // ignore: cast_nullable_to_non_nullable
as String,emiseLe: freezed == emiseLe ? _self.emiseLe : emiseLe // ignore: cast_nullable_to_non_nullable
as DateTime?,payee: null == payee ? _self.payee : payee // ignore: cast_nullable_to_non_nullable
as bool,photo: freezed == photo ? _self.photo : photo // ignore: cast_nullable_to_non_nullable
as String?,cadrage: freezed == cadrage ? _self._cadrage : cadrage // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>?,codePaiement: null == codePaiement ? _self.codePaiement : codePaiement // ignore: cast_nullable_to_non_nullable
as String,prix: null == prix ? _self.prix : prix // ignore: cast_nullable_to_non_nullable
as String,devise: null == devise ? _self.devise : devise // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$Paiement {

 String get reference;@JsonKey(name: 'amount') String get montant;@JsonKey(name: 'currency') String get devise;@JsonKey(name: 'method') String get moyen;@JsonKey(name: 'method_label') String get moyenAffiche;@JsonKey(name: 'operator_label') String get operateur;@JsonKey(name: 'phone') String get telephone;@JsonKey(name: 'status') String get statut; String get note;@JsonKey(name: 'confirmed_at') DateTime? get confirmeLe; Map<String, dynamic>? get instructions;@JsonKey(name: 'test_mode') bool get modeTest;
/// Create a copy of Paiement
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PaiementCopyWith<Paiement> get copyWith => _$PaiementCopyWithImpl<Paiement>(this as Paiement, _$identity);

  /// Serializes this Paiement to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Paiement;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Paiement&&(identical(other.reference, _this.reference) || other.reference == _this.reference)&&(identical(other.montant, _this.montant) || other.montant == _this.montant)&&(identical(other.devise, _this.devise) || other.devise == _this.devise)&&(identical(other.moyen, _this.moyen) || other.moyen == _this.moyen)&&(identical(other.moyenAffiche, _this.moyenAffiche) || other.moyenAffiche == _this.moyenAffiche)&&(identical(other.operateur, _this.operateur) || other.operateur == _this.operateur)&&(identical(other.telephone, _this.telephone) || other.telephone == _this.telephone)&&(identical(other.statut, _this.statut) || other.statut == _this.statut)&&(identical(other.note, _this.note) || other.note == _this.note)&&(identical(other.confirmeLe, _this.confirmeLe) || other.confirmeLe == _this.confirmeLe)&&const DeepCollectionEquality().equals(other.instructions, _this.instructions)&&(identical(other.modeTest, _this.modeTest) || other.modeTest == _this.modeTest));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Paiement;
  return Object.hash(runtimeType,_this.reference,_this.montant,_this.devise,_this.moyen,_this.moyenAffiche,_this.operateur,_this.telephone,_this.statut,_this.note,_this.confirmeLe,const DeepCollectionEquality().hash(_this.instructions),_this.modeTest);
}

@override
String toString() {
  final _this = this as Paiement;
  return 'Paiement(reference: ${_this.reference}, montant: ${_this.montant}, devise: ${_this.devise}, moyen: ${_this.moyen}, moyenAffiche: ${_this.moyenAffiche}, operateur: ${_this.operateur}, telephone: ${_this.telephone}, statut: ${_this.statut}, note: ${_this.note}, confirmeLe: ${_this.confirmeLe}, instructions: ${_this.instructions}, modeTest: ${_this.modeTest})';
}


}

/// @nodoc
abstract mixin class $PaiementCopyWith<$Res>  {
  factory $PaiementCopyWith(Paiement value, $Res Function(Paiement) _then) = _$PaiementCopyWithImpl;
@useResult
$Res call({
 String reference,@JsonKey(name: 'amount') String montant,@JsonKey(name: 'currency') String devise,@JsonKey(name: 'method') String moyen,@JsonKey(name: 'method_label') String moyenAffiche,@JsonKey(name: 'operator_label') String operateur,@JsonKey(name: 'phone') String telephone,@JsonKey(name: 'status') String statut, String note,@JsonKey(name: 'confirmed_at') DateTime? confirmeLe, Map<String, dynamic>? instructions,@JsonKey(name: 'test_mode') bool modeTest
});




}
/// @nodoc
class _$PaiementCopyWithImpl<$Res>
    implements $PaiementCopyWith<$Res> {
  _$PaiementCopyWithImpl(this._self, this._then);

  final Paiement _self;
  final $Res Function(Paiement) _then;

/// Create a copy of Paiement
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? reference = null,Object? montant = null,Object? devise = null,Object? moyen = null,Object? moyenAffiche = null,Object? operateur = null,Object? telephone = null,Object? statut = null,Object? note = null,Object? confirmeLe = freezed,Object? instructions = freezed,Object? modeTest = null,}) {
  return _then(Paiement(
reference: null == reference ? _self.reference : reference // ignore: cast_nullable_to_non_nullable
as String,montant: null == montant ? _self.montant : montant // ignore: cast_nullable_to_non_nullable
as String,devise: null == devise ? _self.devise : devise // ignore: cast_nullable_to_non_nullable
as String,moyen: null == moyen ? _self.moyen : moyen // ignore: cast_nullable_to_non_nullable
as String,moyenAffiche: null == moyenAffiche ? _self.moyenAffiche : moyenAffiche // ignore: cast_nullable_to_non_nullable
as String,operateur: null == operateur ? _self.operateur : operateur // ignore: cast_nullable_to_non_nullable
as String,telephone: null == telephone ? _self.telephone : telephone // ignore: cast_nullable_to_non_nullable
as String,statut: null == statut ? _self.statut : statut // ignore: cast_nullable_to_non_nullable
as String,note: null == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String,confirmeLe: freezed == confirmeLe ? _self.confirmeLe : confirmeLe // ignore: cast_nullable_to_non_nullable
as DateTime?,instructions: freezed == instructions ? _self.instructions : instructions // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>?,modeTest: null == modeTest ? _self.modeTest : modeTest // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [Paiement].
extension PaiementPatterns on Paiement {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Paiement value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Paiement() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Paiement value)  $default,){
final _that = this;
switch (_that) {
case _Paiement():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Paiement value)?  $default,){
final _that = this;
switch (_that) {
case _Paiement() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String reference, @JsonKey(name: 'amount')  String montant, @JsonKey(name: 'currency')  String devise, @JsonKey(name: 'method')  String moyen, @JsonKey(name: 'method_label')  String moyenAffiche, @JsonKey(name: 'operator_label')  String operateur, @JsonKey(name: 'phone')  String telephone, @JsonKey(name: 'status')  String statut,  String note, @JsonKey(name: 'confirmed_at')  DateTime? confirmeLe,  Map<String, dynamic>? instructions, @JsonKey(name: 'test_mode')  bool modeTest)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Paiement() when $default != null:
return $default(_that.reference,_that.montant,_that.devise,_that.moyen,_that.moyenAffiche,_that.operateur,_that.telephone,_that.statut,_that.note,_that.confirmeLe,_that.instructions,_that.modeTest);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String reference, @JsonKey(name: 'amount')  String montant, @JsonKey(name: 'currency')  String devise, @JsonKey(name: 'method')  String moyen, @JsonKey(name: 'method_label')  String moyenAffiche, @JsonKey(name: 'operator_label')  String operateur, @JsonKey(name: 'phone')  String telephone, @JsonKey(name: 'status')  String statut,  String note, @JsonKey(name: 'confirmed_at')  DateTime? confirmeLe,  Map<String, dynamic>? instructions, @JsonKey(name: 'test_mode')  bool modeTest)  $default,) {final _that = this;
switch (_that) {
case _Paiement():
return $default(_that.reference,_that.montant,_that.devise,_that.moyen,_that.moyenAffiche,_that.operateur,_that.telephone,_that.statut,_that.note,_that.confirmeLe,_that.instructions,_that.modeTest);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String reference, @JsonKey(name: 'amount')  String montant, @JsonKey(name: 'currency')  String devise, @JsonKey(name: 'method')  String moyen, @JsonKey(name: 'method_label')  String moyenAffiche, @JsonKey(name: 'operator_label')  String operateur, @JsonKey(name: 'phone')  String telephone, @JsonKey(name: 'status')  String statut,  String note, @JsonKey(name: 'confirmed_at')  DateTime? confirmeLe,  Map<String, dynamic>? instructions, @JsonKey(name: 'test_mode')  bool modeTest)?  $default,) {final _that = this;
switch (_that) {
case _Paiement() when $default != null:
return $default(_that.reference,_that.montant,_that.devise,_that.moyen,_that.moyenAffiche,_that.operateur,_that.telephone,_that.statut,_that.note,_that.confirmeLe,_that.instructions,_that.modeTest);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _Paiement extends Paiement {
  const _Paiement({required this.reference, @JsonKey(name: 'amount') this.montant = '0', @JsonKey(name: 'currency') this.devise = 'CDF', @JsonKey(name: 'method') this.moyen = '', @JsonKey(name: 'method_label') this.moyenAffiche = '', @JsonKey(name: 'operator_label') this.operateur = '', @JsonKey(name: 'phone') this.telephone = '', @JsonKey(name: 'status') this.statut = '', this.note = '', @JsonKey(name: 'confirmed_at') this.confirmeLe,  Map<String, dynamic>? instructions, @JsonKey(name: 'test_mode') this.modeTest = false}): _instructions = instructions,super._();
  factory _Paiement.fromJson(Map<String, dynamic> json) => _$PaiementFromJson(json);

@override final  String reference;
@override@JsonKey(name: 'amount') final  String montant;
@override@JsonKey(name: 'currency') final  String devise;
@override@JsonKey(name: 'method') final  String moyen;
@override@JsonKey(name: 'method_label') final  String moyenAffiche;
@override@JsonKey(name: 'operator_label') final  String operateur;
@override@JsonKey(name: 'phone') final  String telephone;
@override@JsonKey(name: 'status') final  String statut;
@override@JsonKey() final  String note;
@override@JsonKey(name: 'confirmed_at') final  DateTime? confirmeLe;
 final  Map<String, dynamic>? _instructions;
@override Map<String, dynamic>? get instructions {
  final value = _instructions;
  if (value == null) return null;
  if (_instructions is EqualUnmodifiableMapView) return _instructions;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(value);
}

@override@JsonKey(name: 'test_mode') final  bool modeTest;

/// Create a copy of Paiement
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PaiementCopyWith<_Paiement> get copyWith => __$PaiementCopyWithImpl<_Paiement>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PaiementToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Paiement&&(identical(other.reference, reference) || other.reference == reference)&&(identical(other.montant, montant) || other.montant == montant)&&(identical(other.devise, devise) || other.devise == devise)&&(identical(other.moyen, moyen) || other.moyen == moyen)&&(identical(other.moyenAffiche, moyenAffiche) || other.moyenAffiche == moyenAffiche)&&(identical(other.operateur, operateur) || other.operateur == operateur)&&(identical(other.telephone, telephone) || other.telephone == telephone)&&(identical(other.statut, statut) || other.statut == statut)&&(identical(other.note, note) || other.note == note)&&(identical(other.confirmeLe, confirmeLe) || other.confirmeLe == confirmeLe)&&const DeepCollectionEquality().equals(other.instructions, _instructions)&&(identical(other.modeTest, modeTest) || other.modeTest == modeTest));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,reference,montant,devise,moyen,moyenAffiche,operateur,telephone,statut,note,confirmeLe,const DeepCollectionEquality().hash(_instructions),modeTest);
}

@override
String toString() {
    return 'Paiement(reference: $reference, montant: $montant, devise: $devise, moyen: $moyen, moyenAffiche: $moyenAffiche, operateur: $operateur, telephone: $telephone, statut: $statut, note: $note, confirmeLe: $confirmeLe, instructions: $instructions, modeTest: $modeTest)';
}


}

/// @nodoc
abstract mixin class _$PaiementCopyWith<$Res> implements $PaiementCopyWith<$Res> {
  factory _$PaiementCopyWith(_Paiement value, $Res Function(_Paiement) _then) = __$PaiementCopyWithImpl;
@override @useResult
$Res call({
 String reference,@JsonKey(name: 'amount') String montant,@JsonKey(name: 'currency') String devise,@JsonKey(name: 'method') String moyen,@JsonKey(name: 'method_label') String moyenAffiche,@JsonKey(name: 'operator_label') String operateur,@JsonKey(name: 'phone') String telephone,@JsonKey(name: 'status') String statut, String note,@JsonKey(name: 'confirmed_at') DateTime? confirmeLe, Map<String, dynamic>? instructions,@JsonKey(name: 'test_mode') bool modeTest
});




}
/// @nodoc
class __$PaiementCopyWithImpl<$Res>
    implements _$PaiementCopyWith<$Res> {
  __$PaiementCopyWithImpl(this._self, this._then);

  final _Paiement _self;
  final $Res Function(_Paiement) _then;

/// Create a copy of Paiement
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? reference = null,Object? montant = null,Object? devise = null,Object? moyen = null,Object? moyenAffiche = null,Object? operateur = null,Object? telephone = null,Object? statut = null,Object? note = null,Object? confirmeLe = freezed,Object? instructions = freezed,Object? modeTest = null,}) {
  return _then(_Paiement(
reference: null == reference ? _self.reference : reference // ignore: cast_nullable_to_non_nullable
as String,montant: null == montant ? _self.montant : montant // ignore: cast_nullable_to_non_nullable
as String,devise: null == devise ? _self.devise : devise // ignore: cast_nullable_to_non_nullable
as String,moyen: null == moyen ? _self.moyen : moyen // ignore: cast_nullable_to_non_nullable
as String,moyenAffiche: null == moyenAffiche ? _self.moyenAffiche : moyenAffiche // ignore: cast_nullable_to_non_nullable
as String,operateur: null == operateur ? _self.operateur : operateur // ignore: cast_nullable_to_non_nullable
as String,telephone: null == telephone ? _self.telephone : telephone // ignore: cast_nullable_to_non_nullable
as String,statut: null == statut ? _self.statut : statut // ignore: cast_nullable_to_non_nullable
as String,note: null == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String,confirmeLe: freezed == confirmeLe ? _self.confirmeLe : confirmeLe // ignore: cast_nullable_to_non_nullable
as DateTime?,instructions: freezed == instructions ? _self._instructions : instructions // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>?,modeTest: null == modeTest ? _self.modeTest : modeTest // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

// dart format on
