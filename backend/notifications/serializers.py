from rest_framework import serializers

from accounts.models import Role
from .models import KINDS, Device, Notification

# Lien interne de l'application uniquement (ex. « #/messages ») : jamais d'adresse externe dans une notification.
LINK_RE = r"^#/[A-Za-z0-9_\-/?=&.%]*$"
AUDIENCES = ("all",) + tuple(Role.values)


class NotificationSerializer(serializers.ModelSerializer):
    read = serializers.SerializerMethodField()

    class Meta:
        model = Notification
        fields = ("id", "kind", "title", "body", "link", "created_at", "read")

    def get_read(self, obj):
        return obj.read_at is not None


class DeviceSerializer(serializers.ModelSerializer):
    class Meta:
        model = Device
        fields = ("token", "platform")
        extra_kwargs = {"token": {"validators": []}}  # un jeton déjà connu est rattaché au compte connecté (voir la vue)


class SendSerializer(serializers.Serializer):
    to = serializers.ListField(child=serializers.EmailField(), required=False, default=list, max_length=300)
    audience = serializers.ChoiceField(choices=AUDIENCES, required=False, allow_null=True, default=None)
    kind = serializers.ChoiceField(choices=KINDS, default="systeme")
    title = serializers.CharField(max_length=140)
    body = serializers.CharField(max_length=500, required=False, allow_blank=True, default="")
    link = serializers.RegexField(LINK_RE, max_length=200, required=False, allow_blank=True, default="")

    def validate(self, attrs):
        if not attrs["to"] and not attrs["audience"]:
            raise serializers.ValidationError("Indiquez au moins un destinataire.")
        return attrs


class ReadSerializer(serializers.Serializer):
    ids = serializers.ListField(child=serializers.IntegerField(), required=False, default=list, max_length=500)
    all = serializers.BooleanField(required=False, default=False)
