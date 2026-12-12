<#
.SYNOPSIS
Barra laterale dell'emulatore a scomparsa (la fa partire avvia-emulatore.ps1, nascosto).

.DESCRIPTION
La barra con i tasti del telefono (accensione, volume, ruota, indietro, home...) resta nascosta. La mostra
il pulsante "Tasti" nella barra del titolo dell'emulatore, accanto a quello per ridurlo a icona: il pulsante
compare quando il mouse va lì, e solo con un clic su di lui compare la barra; un altro clic la nasconde.
La barra compare sopra il bordo destro del telefono, così le finestre restano dove sono. Resta acceso finché è
acceso l'emulatore, poi esce da solo. Uno solo per emulatore.

.PARAMETER Porta
Porta dell'emulatore (riconosce il processo dell'emulatore da questa).
#>
param([Parameter(Mandatory = $true)][int]$Porta)

$ErrorActionPreference = 'Stop'

# Uno solo per emulatore
$unico = New-Object System.Threading.Mutex($false, "Local\emulatore-barra-laterale-$Porta")
if (-not $unico.WaitOne(0)) { exit 0 }

Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;
public static class Barra {
    [StructLayout(LayoutKind.Sequential)] public struct Rett { public int Sinistra, Alto, Destra, Basso; }
    [StructLayout(LayoutKind.Sequential)] public struct Punto { public int X, Y; }
    public delegate bool Visita(IntPtr finestra, IntPtr dato);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool EnumWindows(Visita visita, IntPtr dato);
    [DllImport("user32.dll")] public static extern int GetWindowThreadProcessId(IntPtr finestra, out int processo);
    [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr finestra);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr finestra);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr finestra);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr finestra, int comando);
    [DllImport("user32.dll")] public static extern bool GetCursorPos(out Punto p);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr finestra, out Rett r);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr finestra, IntPtr dopo, int x, int y, int l, int a, uint opzioni);
    [DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr finestra, int attributo, out Rett r, int dimensione);
    [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr finestra, int attributo, ref int valore, int dimensione);
    public static Rett Visibile(IntPtr finestra) {
        Rett r;
        if (DwmGetWindowAttribute(finestra, 9, out r, Marshal.SizeOf(typeof(Rett))) != 0) GetWindowRect(finestra, out r);
        return r;
    }
    // Dove stanno i pulsanti riduci/ingrandisci/chiudi, rispetto all'angolo della finestra (false se non si sa)
    public static bool Pulsanti(IntPtr finestra, out Rett r) {
        return DwmGetWindowAttribute(finestra, 5, out r, Marshal.SizeOf(typeof(Rett))) == 0 && r.Destra > r.Sinistra;
    }
    [DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr finestra, uint relazione);
    [DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(Punto p);
    [DllImport("user32.dll")] public static extern IntPtr GetAncestor(IntPtr finestra, uint come);
    // La finestra principale sotto il mouse (quella in primo piano in quel punto)
    public static IntPtr SottoIlMouse(Punto p) { return GetAncestor(WindowFromPoint(p), 2); }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr finestra, System.Text.StringBuilder nome, int massimo);
    // La barra laterale: finestra "strumento" di Qt che appartiene a quella principale, stretta e alta
    // (si riconosce anche quando è nascosta)
    public static IntPtr Trova(int processo, IntPtr principale) {
        IntPtr trovata = IntPtr.Zero;
        EnumWindows((f, d) => {
            int p; GetWindowThreadProcessId(f, out p);
            if (p != processo || f == principale || GetWindow(f, 4) != principale) return true;
            var classe = new System.Text.StringBuilder(256);
            GetClassName(f, classe, classe.Capacity);
            if (!classe.ToString().EndsWith("QWindowToolSaveBits")) return true;
            Rett r; GetWindowRect(f, out r);
            int l = r.Destra - r.Sinistra, a = r.Basso - r.Alto;
            if (l > 20 && l < 200 && a > 2 * l) { trovata = f; return false; }
            return true;
        }, IntPtr.Zero);
        return trovata;
    }
}

// Il pulsante "Tasti" nella barra del titolo dell'emulatore: una finestra sempre in primo piano, che compare solo
// quando il mouse è sull'emulatore in quel punto, e non ruba il fuoco quando la si clicca. Non "appartiene" alla
// finestra dell'emulatore: tra due programmi diversi Windows collegherebbe la gestione di mouse e tastiera, e
// l'emulatore aspetterebbe questo script a ogni movimento (lo rendeva lento).
public class Pulsante : Form {
    bool sopra;
    bool acceso;
    public bool Acceso { get { return acceso; } set { acceso = value; Invalidate(); } }
    public Pulsante() {
        FormBorderStyle = FormBorderStyle.None;
        ShowInTaskbar = false;
        StartPosition = FormStartPosition.Manual;
        Font = new Font("Segoe UI", 8.5f, FontStyle.Bold);
        Cursor = Cursors.Hand;
        DoubleBuffered = true;
        MouseEnter += (s, e) => { sopra = true; Invalidate(); };
        MouseLeave += (s, e) => { sopra = false; Invalidate(); };
    }
    protected override CreateParams CreateParams {
        get {
            var cp = base.CreateParams;
            cp.ExStyle |= 0x08000000 | 0x00000080 | 0x00000008;  // WS_EX_NOACTIVATE, WS_EX_TOOLWINDOW, WS_EX_TOPMOST
            return cp;
        }
    }
    protected override bool ShowWithoutActivation { get { return true; } }
    protected override void OnHandleCreated(EventArgs e) {
        base.OnHandleCreated(e);
        int angoli = 3;  // angoli arrotondati piccoli (Windows 11)
        Barra.DwmSetWindowAttribute(Handle, 33, ref angoli, 4);
    }
    protected override void OnPaint(PaintEventArgs e) {
        Color sfondo = acceso ? Color.FromArgb(0, 120, 212) : sopra ? Color.FromArgb(90, 90, 90) : Color.FromArgb(64, 64, 64);
        e.Graphics.Clear(sfondo);
        TextRenderer.DrawText(e.Graphics, acceso ? "Tasti ◂" : "Tasti ▸", Font, ClientRectangle, Color.White,
            TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine);
    }
}
'@
[void][Barra]::SetProcessDPIAware()
Add-Type -AssemblyName System.Windows.Forms

$SW_HIDE = 0
$SWP_MOSTRA = 0x0055      # NOSIZE, NOZORDER, NOACTIVATE, SHOWWINDOW
$SWP_SPOSTA = 0x0014      # NOZORDER, NOACTIVATE
$ATTESA_PULSANTE_MS = 400 # quanto resta visibile il pulsante dopo che il mouse se n'è andato
$MARGINE_PULSANTE = 12    # pixel intorno al pulsante che lo fanno già comparire

function Get-ProcessoEmulatore {
    Get-CimInstance Win32_Process -Filter "Name LIKE 'qemu-system-%'" |
        Where-Object { $_.CommandLine -match "-port\s+$Porta(\s|$)" } | Select-Object -First 1
}

function Test-Dentro($Punto, $R, [int]$Margine) {
    return $Punto.X -ge ($R.Sinistra - $Margine) -and $Punto.X -le ($R.Destra + $Margine) -and
        $Punto.Y -ge ($R.Alto - $Margine) -and $Punto.Y -le ($R.Basso + $Margine)
}

$cim = Get-ProcessoEmulatore
if (-not $cim) { exit 0 }
$processo = Get-Process -Id $cim.ProcessId -ErrorAction SilentlyContinue
if (-not $processo) { exit 0 }
# aspetta che ci sia la finestra dell'emulatore
while (-not $processo.HasExited -and $processo.MainWindowHandle -eq [IntPtr]::Zero) {
    [System.Threading.Thread]::Sleep(200)
    $processo.Refresh()
}
if ($processo.HasExited) { exit 0 }

# Lo stato si tiene in una tabella: i blocchi del timer e del clic la vedono e la cambiano
$stato = @{
    Principale = $processo.MainWindowHandle
    Barra      = [IntPtr]::Zero
    Fissata    = $false     # mostrata con il pulsante: resta finché non si clicca di nuovo
    UltimaSulPulsante = [datetime]::MinValue
}

$pulsante = New-Object Pulsante
$grafica = $pulsante.CreateGraphics()
$scala = $grafica.DpiX / 96.0
$grafica.Dispose()
$pulsante.Size = New-Object System.Drawing.Size([int](58 * $scala), [int](22 * $scala))
$suggerimento = New-Object System.Windows.Forms.ToolTip
$suggerimento.SetToolTip($pulsante, 'Mostra o nasconde i tasti del telefono')

# Porta la barra sopra il bordo destro del telefono, centrata in altezza (anche se Qt l'ha spostata)
function Show-Barra($Telefono) {
    $barra = $stato.Barra
    $r = [Barra]::Visibile($barra)
    $esterno = New-Object Barra+Rett
    [void][Barra]::GetWindowRect($barra, [ref]$esterno)
    $x = $Telefono.Destra - ($r.Destra - $r.Sinistra) - ($r.Sinistra - $esterno.Sinistra)
    $y = $Telefono.Alto + [int](($Telefono.Basso - $Telefono.Alto - ($r.Basso - $r.Alto)) / 2) - ($r.Alto - $esterno.Alto)
    if (-not [Barra]::IsWindowVisible($barra) -or $esterno.Sinistra -ne $x -or $esterno.Alto -ne $y) {
        [void][Barra]::SetWindowPos($barra, [IntPtr]::Zero, $x, $y, 0, 0, $SWP_MOSTRA)
    }
}

function Hide-Barra {
    if ([Barra]::IsWindowVisible($stato.Barra)) { [void][Barra]::ShowWindow($stato.Barra, $SW_HIDE) }
}

# Il pulsante sta nella barra del titolo, subito a sinistra di quello per ridurre a icona
function Set-PosizionePulsante {
    $principale = $stato.Principale
    $esterno = New-Object Barra+Rett
    [void][Barra]::GetWindowRect($principale, [ref]$esterno)
    $visibile = [Barra]::Visibile($principale)
    $tasti = New-Object Barra+Rett
    if ([Barra]::Pulsanti($principale, [ref]$tasti)) {
        $sinistra = $esterno.Sinistra + $tasti.Sinistra
        $alto = $esterno.Alto + $tasti.Alto
        $altezzaTitolo = $tasti.Basso - $tasti.Alto
    } else {
        $sinistra = $visibile.Destra - [int](3 * 46 * $scala)
        $alto = $visibile.Alto
        $altezzaTitolo = [int](30 * $scala)
    }
    $x = $sinistra - $pulsante.Width - [int](6 * $scala)
    $y = $alto + [int](($altezzaTitolo - $pulsante.Height) / 2)
    if ($pulsante.Left -ne $x -or $pulsante.Top -ne $y) { $pulsante.Location = New-Object System.Drawing.Point($x, $y) }
}

# MouseDown e non Click: con due clic vicini il secondo per Windows è un doppio clic e Click non arriva
$pulsante.add_MouseDown({
    param($mittente, $evento)
    if ($evento.Button -ne [System.Windows.Forms.MouseButtons]::Left) { return }
    try {
        $stato.Fissata = -not $stato.Fissata
        $pulsante.Acceso = $stato.Fissata
        if (-not $stato.Fissata -and $stato.Barra -ne [IntPtr]::Zero) { Hide-Barra }
    } catch { }
})

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 100
$timer.add_Tick({ try { Update-Barra } catch { } })  # un errore non deve aprire finestre di errore di .NET

function Update-Barra {
    $processo.Refresh()
    if ($processo.HasExited -or -not [Barra]::IsWindow($stato.Principale)) {
        $timer.Stop()
        $pulsante.Close()
        [System.Windows.Forms.Application]::Exit()
        return
    }
    $principale = $stato.Principale
    if ([Barra]::IsIconic($principale)) {
        if ($pulsante.Visible) { $pulsante.Hide() }
        $stato.Fissata = $false
        $pulsante.Acceso = $false
        if ($stato.Barra -ne [IntPtr]::Zero) { Hide-Barra }
        return
    }
    $punto = New-Object Barra+Punto
    [void][Barra]::GetCursorPos([ref]$punto)

    # Il pulsante compare solo quando il mouse va dove sta (nella barra del titolo), poi sparisce di nuovo
    Set-PosizionePulsante
    $zona = New-Object Barra+Rett
    $zona.Sinistra = $pulsante.Left; $zona.Alto = $pulsante.Top
    $zona.Destra = $pulsante.Right; $zona.Basso = $pulsante.Bottom
    # solo se in quel punto si vede davvero l'emulatore (o il pulsante), non una finestra che gli sta sopra
    $sotto = [Barra]::SottoIlMouse($punto)
    $visibileLi = $sotto -eq $principale -or ($pulsante.Visible -and $sotto -eq $pulsante.Handle)
    if ($visibileLi -and (Test-Dentro $punto $zona ([int]($MARGINE_PULSANTE * $scala)))) {
        $stato.UltimaSulPulsante = Get-Date
        if (-not $pulsante.Visible) { $pulsante.Show() }
    } elseif ($pulsante.Visible -and ((Get-Date) - $stato.UltimaSulPulsante).TotalMilliseconds -gt $ATTESA_PULSANTE_MS) {
        $pulsante.Hide()
    }

    if ($stato.Barra -eq [IntPtr]::Zero -or -not [Barra]::IsWindow($stato.Barra)) {
        $stato.Barra = [Barra]::Trova($processo.Id, $principale)
        if ($stato.Barra -eq [IntPtr]::Zero) { return }
    }
    # Solo il clic sul pulsante la mostra; da nascosta resta nascosta anche se l'emulatore la rimette
    # (lo fa quando la finestra si sposta o cambia misura)
    if ($stato.Fissata) { Show-Barra ([Barra]::Visibile($principale)) } else { Hide-Barra }
}

$timer.Start()
# il pulsante parte nascosto: il ciclo dei messaggi gira finché l'emulatore è acceso
[System.Windows.Forms.Application]::Run()
$timer.Dispose()
$unico.ReleaseMutex()
