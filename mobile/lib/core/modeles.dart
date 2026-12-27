import 'package:freezed_annotation/freezed_annotation.dart';

part 'modeles.freezed.dart';
part 'modeles.g.dart';

/// Compte connecté : `GET /auth/me/` (backend/accounts/serializers.py, UserSerializer).
@freezed
abstract class Utilisateur with _$Utilisateur {
  const Utilisateur._();
  const factory Utilisateur({
    required int id,
    @Default('') String email,
    @JsonKey(name: 'first_name') @Default('') String prenom,
    @JsonKey(name: 'last_name') @Default('') String nom,
    @Default('') String postnom,
    @Default('') String role,
    @Default('') String telephone,
    @Default('') String pays,
    @Default('') String ville,
    @Default('') String universite,
    @Default('') String niveau,
    @Default('') String filiere,
    @Default('') String vacation,
    @JsonKey(name: 'profile_completed') @Default(true) bool profilComplet,

    /// attente | validee | refusee
    @Default('') String inscription,
    @JsonKey(name: 'inscription_note') @Default('') String inscriptionNote,
    String? matricule,
    @JsonKey(name: 'matricule_label') @Default('') String matriculeAffiche,
    @JsonKey(name: 'cohort_mention') @Default('') String mention,
    @JsonKey(name: 'cp_validated_at') DateTime? confirmeParCp,
    @JsonKey(name: 'team_of') int? membreDe,
  }) = _Utilisateur;
  factory Utilisateur.fromJson(Map<String, dynamic> j) => _$UtilisateurFromJson(j);

  bool get etudiant => role == 'etudiant' && membreDe == null;
}

/// Réponse de `GET /cohorte/carte/` : la carte, ou l'étape qui manque (matricule | cohorte | paiement | payee | etudiant).
@freezed
abstract class EtatCarte with _$EtatCarte {
  const factory EtatCarte({@JsonKey(name: 'step') @Default('') String etape, @Default('') String message, @JsonKey(name: 'card') CarteMembre? carte}) = _EtatCarte;
  factory EtatCarte.fromJson(Map<String, dynamic> j) => _$EtatCarteFromJson(j);
}

@freezed
abstract class CarteMembre with _$CarteMembre {
  const factory CarteMembre({
    @Default('') String nom,
    @Default('') String postnom,
    @Default('') String prenom,
    @JsonKey(name: 'university') @Default('') String universite,
    @Default('') String matricule,
    @JsonKey(name: 'matricule_label') @Default('') String matriculeAffiche,

    /// « C1 », « C2 »…
    @JsonKey(name: 'cohort') @Default('') String cohorte,
    @JsonKey(name: 'issued_at') DateTime? emiseLe,
    @JsonKey(name: 'paid') @Default(false) bool payee,

    /// Photo passeport du CV : adresse signée du serveur (« /api/cv/photo/?t=… ») ou « data:image/… », et son cadrage.
    String? photo,
    @JsonKey(name: 'crop') Map<String, dynamic>? cadrage,
    @JsonKey(name: 'pay_code') @Default('') String codePaiement,
    @JsonKey(name: 'price') @Default('0') String prix,
    @JsonKey(name: 'currency') @Default('CDF') String devise,
  }) = _CarteMembre;
  factory CarteMembre.fromJson(Map<String, dynamic> j) => _$CarteMembreFromJson(j);
}

/// Paiement (backend/paiements/views.py, payment_out). [statut] : pending | confirmed | failed | refunded | cancelled.
@freezed
abstract class Paiement with _$Paiement {
  const Paiement._();
  const factory Paiement({
    required String reference,
    @JsonKey(name: 'amount') @Default('0') String montant,
    @JsonKey(name: 'currency') @Default('CDF') String devise,
    @JsonKey(name: 'method') @Default('') String moyen,
    @JsonKey(name: 'method_label') @Default('') String moyenAffiche,
    @JsonKey(name: 'operator_label') @Default('') String operateur,
    @JsonKey(name: 'phone') @Default('') String telephone,
    @JsonKey(name: 'status') @Default('') String statut,
    @Default('') String note,
    @JsonKey(name: 'confirmed_at') DateTime? confirmeLe,
    Map<String, dynamic>? instructions,
    @JsonKey(name: 'test_mode') @Default(false) bool modeTest,
  }) = _Paiement;
  factory Paiement.fromJson(Map<String, dynamic> j) => _$PaiementFromJson(j);

  bool get virement => moyen == 'virement';

  /// Lignes « libellé, valeur » d'un virement.
  List<List<String>> get lignes => [for (final l in (instructions?['lines'] as List?) ?? const []) [for (final x in l as List) '$x']];
}
