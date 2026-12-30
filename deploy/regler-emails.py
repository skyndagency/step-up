"""Lancé sur le serveur par activer-emails.ps1. Entrée, une ligne chacun : hôte, port, expéditeur, adresse d'essai, identifiant, clé.
Rien n'est enregistré tant que le fournisseur n'a pas accepté la clé ET l'e-mail d'essai."""
import os, re, shutil, smtplib, subprocess, sys
from email.message import EmailMessage
from email.utils import formatdate, make_msgid

ENV = sys.argv[1] if len(sys.argv) > 1 else "/opt/stepup/deploy/.env"
RIEN = " : rien n'a ete change."
lignes = [x.strip().lstrip("\ufeff") for x in sys.stdin.buffer.read().decode("utf-8-sig").splitlines() if x.strip()]
if len(lignes) != 6:
    sys.exit("Reponses incompletes" + RIEN)
hote, port, exp, essai, ident, cle = lignes
adr = r"[\w.+-]+@[\w-]+(\.[\w-]+)+"
if not (re.fullmatch(r"[\w.-]+", hote) and port in ("465", "587", "2525") and re.fullmatch(adr, exp) and re.fullmatch(adr, essai)
        and re.fullmatch(r"[\w.+@-]+", ident) and re.fullmatch(r"[\w.+/=-]{8,}", cle)):
    sys.exit("Une des reponses est illisible" + RIEN)
m = EmailMessage()
m["Subject"], m["From"], m["To"], m["Date"] = "Essai des e-mails STEP-Up", f"STEP-Up <{exp}>", essai, formatdate()
m["Message-ID"] = make_msgid(domain=exp.split("@")[1])
m.set_content("Bonjour,\n\nLes e-mails de STEP-Up fonctionnent.\n\nSTEP-Up")
try:
    with (smtplib.SMTP_SSL if port == "465" else smtplib.SMTP)(hote, int(port), timeout=20) as s:
        if port != "465":
            s.starttls()
        s.login(ident, cle)
        s.send_message(m)
except smtplib.SMTPAuthenticationError:
    sys.exit("Le fournisseur refuse cet identifiant ou cette cle" + RIEN)
except smtplib.SMTPException as e:
    sys.exit(f"Le fournisseur refuse l'envoi depuis {exp} ({type(e).__name__}). Le domaine est-il valide chez lui ?" + RIEN)
except OSError as e:
    sys.exit(f"Fournisseur injoignable ({type(e).__name__})" + RIEN)
print("Cle acceptee, e-mail d'essai parti.")
neuf = {"EMAIL_HOST": hote, "EMAIL_PORT": port, "EMAIL_HOST_USER": ident, "EMAIL_HOST_PASSWORD": f"'{cle}'", "EMAIL_FROM": f"STEP-Up <{exp}>"}
garde = [l for l in open(ENV, encoding="utf-8").read().splitlines() if l.split("=", 1)[0].strip() not in neuf]
infos = os.stat(ENV)
os.umask(0o077)
with open(ENV + ".tmp", "w", encoding="utf-8", newline="\n") as f:
    f.write("\n".join(garde + [f"{k}={v}" for k, v in neuf.items()]) + "\n")
shutil.copystat(ENV, ENV + ".tmp")
if hasattr(os, "chown"):
    os.chown(ENV + ".tmp", infos.st_uid, infos.st_gid)
os.replace(ENV + ".tmp", ENV)
compose = ["docker", "compose", "-f", os.path.join(os.path.dirname(ENV), "docker-compose.yml")]
r = subprocess.run(compose + ["up", "-d"], capture_output=True, text=True)
if not r.returncode:  # nginx garde l'ancienne adresse interne de l'api : il doit redemarrer aussi
    r = subprocess.run(compose + ["restart", "web"], capture_output=True, text=True)
if r.returncode:
    sys.exit("Reglage enregistre, mais le redemarrage a echoue : dites-le a Claude.")
print("C'est fait : les e-mails sont actives.")
