from django.contrib.auth import get_user_model
from rest_framework import serializers

from .models import Message

User = get_user_model()


class MessageSerializer(serializers.ModelSerializer):
    sender = serializers.SerializerMethodField()
    to = serializers.ListField(child=serializers.EmailField(), write_only=True, min_length=1, max_length=20)
    recipients = serializers.SlugRelatedField(slug_field="email", many=True, read_only=True)
    read = serializers.SerializerMethodField()

    class Meta:
        model = Message
        fields = ("id", "sender", "to", "recipients", "subject", "body", "created_at", "read")
        read_only_fields = ("id", "sender", "recipients", "created_at", "read")

    def get_sender(self, obj):
        from .services import SYS
        return obj.sender.email if obj.sender_id else SYS

    def get_read(self, obj):
        return obj.read_by.filter(pk=self.context["request"].user.pk).exists()

    def validate_to(self, emails):
        emails = sorted({e.strip().lower() for e in emails})
        users = list(User.objects.filter(email__in=emails, statut="actif"))
        missing = set(emails) - {u.email for u in users}
        if missing:
            raise serializers.ValidationError(f"Destinataire inconnu : {', '.join(sorted(missing))}")
        # Blocages (moderation) : la personne bloquée n'atteint plus celle qui l'a bloquée ; les autres reçoivent le message.
        from moderation.services import bloques_par, ont_bloque
        me = self.context["request"].user
        if any(u.pk in bloques_par(me) for u in users):
            raise serializers.ValidationError("Vous avez bloqué cette personne : débloquez-la dans votre profil pour lui écrire.")
        sourds = ont_bloque(me)
        ouverts = [u for u in users if u.pk not in sourds]
        if not ouverts:
            raise serializers.ValidationError("Cette personne ne reçoit pas vos messages.")
        return ouverts

    def create(self, data):
        users = data.pop("to")
        msg = Message.objects.create(sender=self.context["request"].user, **data)
        msg.recipients.set(users)
        me = self.context["request"].user
        msg.read_by.add(me)
        from notifications.views import notify_users
        notify_users([u for u in users if u.pk != me.pk], "message", f"Nouveau message de {me.get_full_name() or me}", msg.subject, "#/messages", actor=me)
        return msg
