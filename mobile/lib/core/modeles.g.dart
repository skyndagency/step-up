// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'modeles.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Utilisateur _$UtilisateurFromJson(Map<String, dynamic> json) => _Utilisateur(
  id: (json['id'] as num).toInt(),
  email: json['email'] as String? ?? '',
  prenom: json['first_name'] as String? ?? '',
  nom: json['last_name'] as String? ?? '',
  postnom: json['postnom'] as String? ?? '',
  role: json['role'] as String? ?? '',
  telephone: json['telephone'] as String? ?? '',
  pays: json['pays'] as String? ?? '',
  ville: json['ville'] as String? ?? '',
  organisation: json['organisation'] as String? ?? '',
  adresse: json['adresse'] as String? ?? '',
  universite: json['universite'] as String? ?? '',
  niveau: json['niveau'] as String? ?? '',
  filiere: json['filiere'] as String? ?? '',
  vacation: json['vacation'] as String? ?? '',
  profilComplet: json['profile_completed'] as bool? ?? true,
  inscription: json['inscription'] as String? ?? '',
  inscriptionNote: json['inscription_note'] as String? ?? '',
  matricule: json['matricule'] as String?,
  matriculeAffiche: json['matricule_label'] as String? ?? '',
  mention: json['cohort_mention'] as String? ?? '',
  confirmeParCp: json['cp_validated_at'] == null
      ? null
      : DateTime.parse(json['cp_validated_at'] as String),
  membreDe: (json['team_of'] as num?)?.toInt(),
  aUnMotDePasse: json['has_password'] as bool? ?? true,
  fonction: json['fonction'] as String? ?? '',
  taches: json['tasks'] == null ? const [] : _listeTaches(json['tasks']),
  tachesRetirees: json['disabled_tasks'] == null
      ? const []
      : _listeTaches(json['disabled_tasks']),
);

Map<String, dynamic> _$UtilisateurToJson(_Utilisateur instance) =>
    <String, dynamic>{
      'id': instance.id,
      'email': instance.email,
      'first_name': instance.prenom,
      'last_name': instance.nom,
      'postnom': instance.postnom,
      'role': instance.role,
      'telephone': instance.telephone,
      'pays': instance.pays,
      'ville': instance.ville,
      'organisation': instance.organisation,
      'adresse': instance.adresse,
      'universite': instance.universite,
      'niveau': instance.niveau,
      'filiere': instance.filiere,
      'vacation': instance.vacation,
      'profile_completed': instance.profilComplet,
      'inscription': instance.inscription,
      'inscription_note': instance.inscriptionNote,
      'matricule': instance.matricule,
      'matricule_label': instance.matriculeAffiche,
      'cohort_mention': instance.mention,
      'cp_validated_at': instance.confirmeParCp?.toIso8601String(),
      'team_of': instance.membreDe,
      'has_password': instance.aUnMotDePasse,
      'fonction': instance.fonction,
      'tasks': instance.taches,
      'disabled_tasks': instance.tachesRetirees,
    };

_EtatCarte _$EtatCarteFromJson(Map<String, dynamic> json) => _EtatCarte(
  etape: json['step'] as String? ?? '',
  message: json['message'] as String? ?? '',
  carte: json['card'] == null
      ? null
      : CarteMembre.fromJson(json['card'] as Map<String, dynamic>),
);

Map<String, dynamic> _$EtatCarteToJson(_EtatCarte instance) =>
    <String, dynamic>{
      'step': instance.etape,
      'message': instance.message,
      'card': instance.carte,
    };

_CarteMembre _$CarteMembreFromJson(Map<String, dynamic> json) => _CarteMembre(
  nom: json['nom'] as String? ?? '',
  postnom: json['postnom'] as String? ?? '',
  prenom: json['prenom'] as String? ?? '',
  universite: json['university'] as String? ?? '',
  matricule: json['matricule'] as String? ?? '',
  matriculeAffiche: json['matricule_label'] as String? ?? '',
  cohorte: json['cohort'] as String? ?? '',
  emiseLe: json['issued_at'] == null
      ? null
      : DateTime.parse(json['issued_at'] as String),
  payee: json['paid'] as bool? ?? false,
  photo: json['photo'] as String?,
  cadrage: json['crop'] as Map<String, dynamic>?,
  codePaiement: json['pay_code'] as String? ?? '',
  prix: json['price'] as String? ?? '0',
  devise: json['currency'] as String? ?? 'CDF',
);

Map<String, dynamic> _$CarteMembreToJson(_CarteMembre instance) =>
    <String, dynamic>{
      'nom': instance.nom,
      'postnom': instance.postnom,
      'prenom': instance.prenom,
      'university': instance.universite,
      'matricule': instance.matricule,
      'matricule_label': instance.matriculeAffiche,
      'cohort': instance.cohorte,
      'issued_at': instance.emiseLe?.toIso8601String(),
      'paid': instance.payee,
      'photo': instance.photo,
      'crop': instance.cadrage,
      'pay_code': instance.codePaiement,
      'price': instance.prix,
      'currency': instance.devise,
    };

_Paiement _$PaiementFromJson(Map<String, dynamic> json) => _Paiement(
  reference: json['reference'] as String,
  montant: json['amount'] as String? ?? '0',
  devise: json['currency'] as String? ?? 'CDF',
  moyen: json['method'] as String? ?? '',
  moyenAffiche: json['method_label'] as String? ?? '',
  operateur: json['operator_label'] as String? ?? '',
  telephone: json['phone'] as String? ?? '',
  statut: json['status'] as String? ?? '',
  note: json['note'] as String? ?? '',
  confirmeLe: json['confirmed_at'] == null
      ? null
      : DateTime.parse(json['confirmed_at'] as String),
  instructions: json['instructions'] as Map<String, dynamic>?,
  modeTest: json['test_mode'] as bool? ?? false,
);

Map<String, dynamic> _$PaiementToJson(_Paiement instance) => <String, dynamic>{
  'reference': instance.reference,
  'amount': instance.montant,
  'currency': instance.devise,
  'method': instance.moyen,
  'method_label': instance.moyenAffiche,
  'operator_label': instance.operateur,
  'phone': instance.telephone,
  'status': instance.statut,
  'note': instance.note,
  'confirmed_at': instance.confirmeLe?.toIso8601String(),
  'instructions': instance.instructions,
  'test_mode': instance.modeTest,
};
