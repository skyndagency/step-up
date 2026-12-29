# Active les notifications de l'application Android avec le fichier google-services.json de Firebase.
# Le fichier reste sur cet ordinateur : seules quatre valeurs publiques partent vers le serveur.
param([string]$Fichier = '', [string]$Serveur = 'root@191.45.1.117')
$ErrorActionPreference = 'Stop'
$paquet = 'org.oyobiso.stepup'
if (-not $Fichier) {
  $dossier = Join-Path $env:USERPROFILE 'Downloads'
  $trouve = Get-ChildItem -Path $dossier -Filter 'google-services*.json' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if ($trouve) { $Fichier = $trouve.FullName }
  else {
    Write-Host 'Fichier absent du dossier Telechargements : choisissez-le dans la fenetre.'
    Add-Type -AssemblyName System.Windows.Forms
    $f = New-Object System.Windows.Forms.OpenFileDialog
    $f.Title = 'Choisissez google-services.json'; $f.Filter = 'Fichier Firebase (*.json)|*.json'
    if ($f.ShowDialog() -ne 'OK') { Write-Host "Aucun fichier choisi. Rien n'a ete change."; exit 1 }
    $Fichier = $f.FileName
  }
}
Write-Host "Fichier lu : $Fichier"
try { $j = Get-Content -LiteralPath $Fichier -Raw -Encoding UTF8 | ConvertFrom-Json } catch { Write-Host "Fichier illisible. Rien n'a ete change."; exit 1 }
$client = @($j.client | Where-Object { $_.client_info.android_client_info.package_name -ceq $paquet })[0]
if (-not $client) { Write-Host "Ce fichier ne contient pas l'application $paquet. Verifiez le nom du package dans Firebase. Rien n'a ete change."; exit 1 }
$valeurs = @($j.project_info.project_id, $j.project_info.project_number, $client.client_info.mobilesdk_app_id, @($client.api_key)[0].current_key)
if (@($valeurs | Where-Object { $_ }).Count -ne 4) { Write-Host "Fichier incomplet : telechargez-le a nouveau. Rien n'a ete change."; exit 1 }
scp -q "$PSScriptRoot\regler-notifications.py" "${Serveur}:/tmp/regler-notifications.py"
if ($LASTEXITCODE) { Write-Host "Serveur injoignable. Rien n'a ete change."; exit 1 }
($valeurs -join "`n") | ssh $Serveur "python3 /tmp/regler-notifications.py; c=`$?; rm -f /tmp/regler-notifications.py; exit `$c"
exit $LASTEXITCODE
