# Active les e-mails de STEP-Up avec un compte Gmail. Le mot de passe est saisi ici, masque, et part seulement vers le serveur.
param([string]$Adresse = 'skyndo@gmail.com', [string]$Serveur = 'root@191.45.1.117')
$ErrorActionPreference = 'Stop'
Write-Host "Adresse d'envoi : $Adresse"
$s = Read-Host "Mot de passe d'application Google (16 lettres, rien ne s'affiche)" -AsSecureString
$p = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
try { $m = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($p) -replace '\s', '' } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($p) }
if ($m -cnotmatch '^[a-z]{16}$') { Write-Host "Il faut exactement 16 lettres minuscules. Rien n'a ete change."; exit 1 }
scp -q "$PSScriptRoot\regler-emails.py" "${Serveur}:/tmp/regler-emails.py"
if ($LASTEXITCODE) { Write-Host 'Serveur injoignable. Rien n''a ete change.'; exit 1 }
"$Adresse`n$m" | ssh $Serveur "python3 /tmp/regler-emails.py; c=`$?; rm -f /tmp/regler-emails.py; exit `$c"
$m = $null
