"""Lancé sur le serveur par activer-emails.ps1. Entrée : adresse Gmail, puis mot de passe d'application (une ligne chacun)."""
import os, re, shutil, smtplib, subprocess, sys

ENV = sys.argv[1] if len(sys.argv) > 1 else "/opt/stepup/deploy/.env"
adresse, mdp = [x.strip().lstrip("\ufeff") for x in sys.stdin.buffer.read().decode("utf-8-sig").splitlines() if x.strip()][:2]
if not re.fullmatch(r"[\w.+-]+@[\w-]+(\.[\w-]+)+", adresse) or not re.fullmatch(r"[a-z]{16}", mdp):
    sys.exit("Adresse ou mot de passe illisible : rien n'a ete change.")
try:
    with smtplib.SMTP_SSL("smtp.gmail.com", 465, timeout=20) as s:
        s.login(adresse, mdp)
except smtplib.SMTPAuthenticationError:
    sys.exit("Gmail refuse cette adresse ou ce mot de passe d'application : rien n'a ete change.")
except OSError as e:
    sys.exit(f"Gmail injoignable ({type(e).__name__}) : rien n'a ete change.")
print("Gmail accepte le mot de passe.")
neuf = {"EMAIL_HOST": "smtp.gmail.com", "EMAIL_PORT": "465", "EMAIL_HOST_USER": adresse, "EMAIL_HOST_PASSWORD": mdp}
lignes = [l for l in open(ENV, encoding="utf-8").read().splitlines() if l.split("=", 1)[0].strip() not in neuf]
infos = os.stat(ENV)
os.umask(0o077)
with open(ENV + ".tmp", "w", encoding="utf-8", newline="\n") as f:
    f.write("\n".join(lignes + [f"{k}={v}" for k, v in neuf.items()]) + "\n")
shutil.copystat(ENV, ENV + ".tmp")
if hasattr(os, "chown"):
    os.chown(ENV + ".tmp", infos.st_uid, infos.st_gid)
os.replace(ENV + ".tmp", ENV)
compose = ["docker", "compose", "-f", os.path.join(os.path.dirname(ENV), "docker-compose.yml")]
r = subprocess.run(compose + ["up", "-d"], capture_output=True, text=True)
if not r.returncode:  # nginx garde l'ancienne adresse interne de l'api : il doit redemarrer aussi
    r = subprocess.run(compose + ["restart", "web"], capture_output=True, text=True)
sys.exit("Reglage enregistre, mais le redemarrage a echoue : dites-le a Claude." if r.returncode else print("C'est fait : les e-mails sont actives.") or 0)
