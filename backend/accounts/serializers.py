from django.contrib.auth import password_validation
from django.core.exceptions import ValidationError as DjangoValidationError
from rest_framework import serializers

from .models import SELF_SERVICE_ROLES, Inscription, Role, Statut, User

# Équipe : toujours en lecture seule ici (modifiées uniquement par /api/auth/team/).
TEAM_FIELDS = ("team_of", "team_owner_email", "fonction", "tasks", "disabled_tasks")
PUBLIC_FIELDS = ("id", "email", "first_name", "last_name", "role", "statut", "organisation",
                 "telephone", "pays", "ville", "universite", "niveau", "filiere", "adresse", "su_id",
                 "date_joined", "last_login", "profile_completed", "matricule", "promotion", "groupe", "vacation", "promotion_year",
                 "inscription", "inscription_note", "inscription_at", "postnom", "cp_validated_at")


def _check_password(password, user):
    try:
        password_validation.validate_password(password, user)
    except DjangoValidationError as exc:
        raise serializers.ValidationError(list(exc.messages))


class UserSerializer(serializers.ModelSerializer):
    # Faux pour un compte créé avec Google tant qu'aucun mot de passe local n'a été défini.
    has_password = serializers.SerializerMethodField()
    team_owner_email = serializers.EmailField(source="team_of.email", read_only=True, default=None)
    # Matricule avec sa mention de Cohorte (« · C1 » candidat, « · C1-A » admis) et carte de membre.
    matricule_label = serializers.SerializerMethodField()
    cohort_mention = serializers.SerializerMethodField()

    class Meta:
        model = User
        fields = PUBLIC_FIELDS + ("has_password", "matricule_label", "cohort_mention") + TEAM_FIELDS
        # Promotion et groupe : modifiés seulement par la confirmation annuelle (auditoires), jamais librement.
        read_only_fields = ("id", "email", "role", "statut", "su_id", "date_joined", "last_login", "profile_completed",
                            "matricule", "promotion", "groupe", "vacation", "promotion_year",
                            "inscription", "inscription_note", "inscription_at", "cp_validated_at") + TEAM_FIELDS

    def validate(self, attrs):
        if type(self) is UserSerializer and self.instance is not None:
            from auditoires.services import Refus, verifier_profil_membre
            from universites.espace import refus_de_changer
            for k in ("universite", "organisation"):
                non = k in attrs and refus_de_changer(self.instance, attrs[k], k)
                if non:
                    raise serializers.ValidationError({"detail": non})
            try:
                return verifier_profil_membre(self.instance, attrs)
            except Refus as e:
                raise serializers.ValidationError({"detail": str(e)})
        return attrs

    def get_has_password(self, obj):
        return obj.has_usable_password()

    def get_cohort_mention(self, obj):
        from cohorte.flow import mention
        return mention(obj)

    def get_matricule_label(self, obj):
        from cohorte.flow import matricule_label
        return matricule_label(obj)


class RegisterSerializer(serializers.ModelSerializer):
    password = serializers.CharField(write_only=True, trim_whitespace=False, max_length=128)
    password_confirm = serializers.CharField(write_only=True, trim_whitespace=False, max_length=128)
    role = serializers.ChoiceField(choices=[(r.value, r.label) for r in SELF_SERVICE_ROLES])

    class Meta:
        model = User
        fields = ("email", "first_name", "last_name", "role", "organisation", "telephone", "pays", "ville",
                  "universite", "niveau", "filiere", "vacation", "postnom", "password", "password_confirm")
        extra_kwargs = {"first_name": {"required": True, "allow_blank": False},
                        "last_name": {"required": True, "allow_blank": False}}

    def validate_email(self, value):
        value = value.strip().lower()
        if User.objects.filter(email__iexact=value).exists():
            raise serializers.ValidationError("Un compte existe déjà avec cette adresse e-mail.")
        return value

    def validate(self, attrs):
        if attrs["password"] != attrs.pop("password_confirm"):
            raise serializers.ValidationError({"password_confirm": "Les mots de passe ne correspondent pas."})
        if attrs["role"] == Role.ENTREPRISE and not attrs.get("organisation", "").strip():
            raise serializers.ValidationError({"organisation": "Indiquez le nom de l'entreprise."})
        candidate = User(**{k: v for k, v in attrs.items() if k != "password"})
        try:
            _check_password(attrs["password"], candidate)
        except serializers.ValidationError as exc:
            raise serializers.ValidationError({"password": exc.detail})
        return attrs

    def create(self, data):
        pw = data.pop("password")
        # Les comptes entreprise attendent la validation du super administrateur.
        data["statut"] = Statut.EN_ATTENTE if data["role"] == Role.ENTREPRISE else Statut.ACTIF
        # Étudiant inscrit en ligne : la Coordination valide son inscription, puis le matricule est attribué.
        # (Inscrit par une campagne : validé aussitôt au rattachement, campagnes.views.JoinView.)
        if data["role"] == Role.ETUDIANT:
            data["inscription"] = Inscription.ATTENTE
        return User.objects.create_user(password=pw, **data)


class LoginSerializer(serializers.Serializer):
    email = serializers.EmailField()
    password = serializers.CharField(trim_whitespace=False, max_length=128)


class ChangePasswordSerializer(serializers.Serializer):
    # Facultatif seulement pour un compte sans mot de passe local (créé avec Google) : il en définit un.
    old_password = serializers.CharField(trim_whitespace=False, max_length=128, required=False, allow_blank=True)
    new_password = serializers.CharField(trim_whitespace=False, max_length=128)
    new_password_confirm = serializers.CharField(trim_whitespace=False, max_length=128)

    def validate(self, attrs):
        user = self.context["request"].user
        if user.has_usable_password() and not user.check_password(attrs.get("old_password", "")):
            raise serializers.ValidationError({"old_password": "Mot de passe actuel incorrect."})
        if attrs["new_password"] != attrs["new_password_confirm"]:
            raise serializers.ValidationError({"new_password_confirm": "Les mots de passe ne correspondent pas."})
        try:
            _check_password(attrs["new_password"], user)
        except serializers.ValidationError as exc:
            raise serializers.ValidationError({"new_password": exc.detail})
        return attrs


class CompleteProfileSerializer(serializers.ModelSerializer):
    """Fin d'inscription d'un compte créé avec Google : mêmes données obligatoires que l'inscription
    classique (formulaire), sans mot de passe. Le rôle et l'e-mail viennent du compte."""
    accept_terms = serializers.BooleanField(write_only=True)

    class Meta:
        model = User
        fields = ("first_name", "last_name", "postnom", "telephone", "pays", "ville", "universite", "niveau", "filiere", "vacation",
                  "organisation", "adresse", "accept_terms")
        extra_kwargs = {"first_name": {"required": True, "allow_blank": False},
                        "last_name": {"required": True, "allow_blank": False},
                        "pays": {"required": True, "allow_blank": False},
                        "ville": {"required": True, "allow_blank": False}}

    def validate_pays(self, value):
        value = value.strip().upper()
        if len(value) != 2 or not value.isalpha():
            raise serializers.ValidationError("Choisissez votre pays.")
        return value

    def validate(self, attrs):
        if not attrs.pop("accept_terms", False):
            raise serializers.ValidationError({"accept_terms": "Acceptez les conditions d’utilisation."})
        attrs = {k: v.strip() if isinstance(v, str) else v for k, v in attrs.items()}
        role, errors = self.instance.role, {}
        if role == Role.ETUDIANT:
            for field, msg in (("universite", "Choisissez votre université."), ("niveau", "Choisissez votre niveau d’étude."),
                               ("filiere", "Indiquez votre filière.")):
                if not attrs.get(field):
                    errors[field] = msg
        elif role == Role.ENTREPRISE:
            if not attrs.get("organisation"):
                errors["organisation"] = "Indiquez le nom de l'entreprise."
            if len(attrs.get("adresse", "")) < 8:
                errors["adresse"] = "Indiquez l’adresse du siège."
        if errors:
            raise serializers.ValidationError(errors)
        return attrs


class AdminUserSerializer(serializers.ModelSerializer):
    """Édition par le super administrateur : rôle et statut modifiables."""
    team_owner_email = serializers.EmailField(source="team_of.email", read_only=True, default=None)

    class Meta:
        model = User
        fields = PUBLIC_FIELDS + TEAM_FIELDS
        # Inscription et matricule : seulement par /api/auth/inscriptions/ (validation de la Coordination).
        read_only_fields = ("id", "email", "date_joined", "last_login", "team_of", "team_owner_email", "fonction", "tasks",
                            "matricule", "inscription", "inscription_note", "inscription_at")

    def validate(self, attrs):
        inst = self.instance
        if inst is not None and inst.role == Role.ETUDIANT and "universite" in attrs:
            from auditoires.services import membership_of
            from universites.espace import meme
            m = membership_of(inst)
            if m and not meme(attrs["universite"], m.auditoire.university):
                raise serializers.ValidationError({"detail": f"Cet étudiant est membre de l’auditoire {m.auditoire.name} : il doit d’abord le quitter."})
        if "disabled_tasks" in self.initial_data and inst is not None:
            from . import team
            probe = type("U", (), {"role": attrs.get("role", inst.role)})
            try:
                attrs["disabled_tasks"] = team.clean_disabled(probe, self.initial_data.get("disabled_tasks"))
            except ValueError as e:
                raise serializers.ValidationError({"disabled_tasks": str(e)})
        if inst is not None and "role" in attrs and attrs["role"] != inst.role and "disabled_tasks" not in self.initial_data:
            attrs["disabled_tasks"] = []  # nouveau rôle : nouvelles tâches, toutes actives
        if inst is not None and inst.role == Role.SUPERADMIN:
            demote = attrs.get("role", inst.role) != Role.SUPERADMIN or attrs.get("statut", inst.statut) != Statut.ACTIF
            others = User.objects.filter(role=Role.SUPERADMIN, statut=Statut.ACTIF).exclude(pk=inst.pk).exists()
            if demote and not others:
                raise serializers.ValidationError("Impossible : c'est le dernier super administrateur actif.")
        return attrs
