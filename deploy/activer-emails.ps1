# Active les e-mails de STEP-Up avec Brevo (ou un autre fournisseur). La cle est saisie ici, masquee, et part seulement vers le serveur.
param([string]$Expediteur = 'notifications@oyobiso.org', [string]$Hote = 'smtp-relay.brevo.com', [int]$Port = 587, [string]$Serveur = 'root@191.45.1.117')
$ErrorActionPreference = 'Stop'
Write-Host "Fournisseur : $Hote    Expediteur : $Expediteur"
$id = (Read-Host "Identifiant SMTP (page SMTP et API de Brevo)").Trim()
$s = Read-Host "Cle SMTP (rien ne s'affiche)" -AsSecureString
$essai = (Read-Host "Votre adresse, pour recevoir un e-mail d'essai").Trim()
$p = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
try { $m = ([Runtime.InteropServices.Marshal]::PtrToStringBSTR($p)).Trim() } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($p) }
if (-not $id -or -not $m -or -not $essai) { Write-Host "Il manque une reponse. Rien n'a ete change."; exit 1 }
scp -q "$PSScriptRoot\regler-emails.py" "${Serveur}:/tmp/regler-emails.py"
if ($LASTEXITCODE) { Write-Host 'Serveur injoignable. Rien n''a ete change.'; exit 1 }
"$Hote`n$Port`n$Expediteur`n$essai`n$id`n$m" | ssh $Serveur "python3 /tmp/regler-emails.py; c=`$?; rm -f /tmp/regler-emails.py; exit `$c"
$m = $null
