<#
  Evita che il PC si blocchi (e vada spento col tasto) quando l'emulatore è acceso.

  L'emulatore Android su Windows può usare due "motori" di virtualizzazione:
  - AEHD: un driver di Google che lavora dentro Windows (nel kernel). Google l'ha dismesso, e sui processori
    Intel di 12a/13a/14a generazione (core P ed E) può bloccare tutto il PC senza schermata blu;
  - WHPX (Piattaforma hypervisor Windows): quello di Microsoft, consigliato da Google.
  Questo script attiva WHPX e spegne AEHD. Poi va riavviato il PC; l'emulatore usa WHPX da solo.

  Uso (si apre da solo come amministratore, Windows chiede conferma):
    powershell -ExecutionPolicy Bypass -File emulatore\ripara-blocchi.ps1
  Per tornare come prima:
    powershell -ExecutionPolicy Bypass -File emulatore\ripara-blocchi.ps1 -Annulla
#>
param([switch]$Annulla)

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) {
    $argomenti = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    if ($Annulla) { $argomenti += ' -Annulla' }
    Start-Process powershell.exe -Verb RunAs -ArgumentList $argomenti
    exit
}

$registro = Join-Path $env:TEMP 'emulatore-ripara-blocchi.log'
Start-Transcript -Path $registro -Force | Out-Null
try {
    if (Get-Process -Name 'qemu-system-*', 'emulator' -ErrorAction SilentlyContinue) {
        throw "L'emulatore è acceso: chiudilo e rilancia questo script."
    }
    if ($Annulla) {
        Write-Host 'Riattivo AEHD e spengo la Piattaforma hypervisor Windows...' -ForegroundColor Cyan
        sc.exe config aehd start= system | Out-Null
        Disable-WindowsOptionalFeature -Online -FeatureName HypervisorPlatform -NoRestart | Out-Null
    } else {
        Write-Host '1/3 Attivo la Piattaforma hypervisor Windows (WHPX)...' -ForegroundColor Cyan
        $f = Enable-WindowsOptionalFeature -Online -FeatureName HypervisorPlatform -All -NoRestart
        Write-Host "    fatto$(if ($f.RestartNeeded) { ' (serve il riavvio)' })"
        Write-Host '2/3 L''hypervisor di Windows deve partire con il PC...' -ForegroundColor Cyan
        bcdedit /set hypervisorlaunchtype auto | Out-Null
        Write-Host '    fatto'
        Write-Host '3/3 Spengo AEHD (il driver che può bloccare il PC)...' -ForegroundColor Cyan
        if (Get-Service aehd -ErrorAction SilentlyContinue) {
            sc.exe stop aehd | Out-Null
            sc.exe config aehd start= disabled | Out-Null
            Write-Host '    fatto'
        } else {
            Write-Host '    non installato: niente da fare'
        }
    }
    Write-Host ''
    Write-Host 'Finito. RIAVVIA IL PC perché le modifiche abbiano effetto.' -ForegroundColor Green
    Write-Host "(registro: $registro)" -ForegroundColor DarkGray
} catch {
    Write-Host "Errore: $($_.Exception.Message)" -ForegroundColor Red
} finally {
    Stop-Transcript | Out-Null
    Read-Host 'Premi Invio per chiudere'
}
