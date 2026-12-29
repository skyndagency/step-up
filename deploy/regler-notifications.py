"""Lancé sur le serveur par activer-notifications.ps1.
Entrée, une ligne chacun : identifiant du projet, numéro du projet, identifiant de l'application Android, clé Android."""
import json, os, re, shutil, subprocess, sys, time, urllib.request

ENV = sys.argv[1] if len(sys.argv) > 1 else "/opt/stepup/deploy/.env"
CONFIG = "https://stepup.oyobiso.org/api/auth/config/"
recu = [x.strip().lstrip("\ufeff") for x in sys.stdin.buffer.read().decode("utf-8-sig").splitlines() if x.strip()]
if len(recu) != 4 or not re.fullmatch(r"1:\d+:android:[0-9a-f]+", recu[2]) or not re.fullmatch(r"[\w.-]{20,120}", recu[3], re.ASCII):
    sys.exit("Valeurs illisibles : rien n'a ete change.")
projet, numero, app, cle = recu
lignes = open(ENV, encoding="utf-8").read().splitlines()
actuel = {k.strip(): v.strip().strip("\"'") for k, _, v in (l.partition("=") for l in lignes if "=" in l and not l.lstrip().startswith("#"))}
# Le serveur envoie avec le compte de service du projet du site : une application d'un autre projet ne recevrait rien.
if actuel.get("FIREBASE_PROJECT_ID") != projet or actuel.get("FIREBASE_SENDER_ID") != numero:
    sys.exit("Ce fichier vient d'un autre projet Firebase que celui du site : rien n'a ete change.\n"
             f"Ajoutez l'application Android dans le projet {actuel.get('FIREBASE_PROJECT_ID') or '(non regle)'}.")
neuf = {"FIREBASE_ANDROID_APP_ID": app, "FIREBASE_ANDROID_API_KEY": cle}
lignes = [l for l in lignes if l.split("=", 1)[0].strip() not in neuf]
infos = os.stat(ENV)
os.umask(0o077)
with open(ENV + ".tmp", "w", encoding="utf-8", newline="\n") as f:
    f.write("\n".join(lignes + [f"{k}={v}" for k, v in neuf.items()]) + "\n")
shutil.copystat(ENV, ENV + ".tmp")
if hasattr(os, "chown"):
    os.chown(ENV + ".tmp", infos.st_uid, infos.st_gid)
os.replace(ENV + ".tmp", ENV)
print("Reglage enregistre. Redemarrage du serveur...", flush=True)
compose = ["docker", "compose", "-f", os.path.join(os.path.dirname(ENV), "docker-compose.yml")]
r = subprocess.run(compose + ["up", "-d", "api", "rappels"], capture_output=True, text=True)
if not r.returncode:  # nginx garde l'ancienne adresse interne de l'api : il doit redemarrer aussi
    r = subprocess.run(compose + ["restart", "web"], capture_output=True, text=True)
if r.returncode:
    sys.exit("Reglage enregistre, mais le redemarrage a echoue : dites-le a Claude.")
for _ in range(20):
    time.sleep(3)
    try:
        with urllib.request.urlopen(CONFIG, timeout=10) as rep:
            if ((json.load(rep).get("android") or {}).get("firebase") or {}).get("appId") == app:
                print("C'est fait : les notifications de l'application Android sont activees.")
                sys.exit(0)
    except (OSError, ValueError):
        pass  # le serveur redémarre
sys.exit("Reglage enregistre, mais le site ne le montre pas encore : dites-le a Claude.")
