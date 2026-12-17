# Selector de Reinos - lanzador para World of Warcraft 3.3.5a (servidores privados)
# Ver README.md
#
# Uso normal: doble clic en "Lanzador WoW.cmd".
# Parametros de prueba:
#   -Captura <archivo.png>  dibuja la ventana en un PNG y sale (no toca el cliente)
#   -Cliente <carpeta>      usa esa carpeta de WoW en lugar de la guardada/detectada
param([string]$Captura, [string]$Cliente)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Drawing, System.Windows.Forms

$Aqui     = Split-Path -Parent $MyInvocation.MyCommand.Path
$Src      = Join-Path $Aqui 'src'
$Assets   = Join-Path $Aqui 'assets'
$Lista    = Join-Path $Aqui 'servidores.txt'
$Ejemplo  = Join-Path $Aqui 'servidores.ejemplo.txt'
$Prefs    = Join-Path $Aqui 'preferencias.txt'
$VersionAssets = '1'

$iA = [char]0xED   # i con tilde
$Verde = '#FF3DDC5A'; $Rojo = '#FFE0453A'; $Gris = '#FF8A8A8A'

function Show-Error([string]$t) { [System.Windows.MessageBox]::Show($t, 'Selector de Reinos', 'OK', 'Warning') | Out-Null }

# ---------- preferencias ----------
function Get-Pref([string]$k) {
    if (Test-Path $Prefs) { foreach ($l in Get-Content $Prefs -Encoding UTF8) { if ($l -like "$k=*") { return $l.Substring($k.Length + 1) } } }
    $null
}
function Set-Pref([string]$k, [string]$v) {
    $l = @(); if (Test-Path $Prefs) { $l = @(Get-Content $Prefs -Encoding UTF8 | Where-Object { $_ -notlike "$k=*" }) }
    $l += "$k=$v"; Set-Content -Path $Prefs -Value $l -Encoding UTF8
}

# ---------- cliente de WoW ----------
function Test-Cliente([string]$d) { $d -and (Test-Path (Join-Path $d 'Wow.exe')) -and (Test-Path (Join-Path $d 'Data')) }
function Get-WowVersion([string]$d) {
    try { (Get-Item (Join-Path $d 'Wow.exe')).VersionInfo.FileVersion -replace ',\s*', '.' } catch { '' }
}
function Find-Cliente {
    # 1) carpeta junto a (o por encima de) el lanzador
    $p = $Aqui
    while ($p) { if (Test-Cliente $p) { return $p }; $p = Split-Path -Parent $p }
    # 2) busqueda poco profunda en discos y carpetas habituales
    $raices = @()
    foreach ($dr in [IO.DriveInfo]::GetDrives()) { if ($dr.DriveType -eq 'Fixed' -and $dr.IsReady) { $raices += $dr.RootDirectory.FullName } }
    foreach ($k in 'Desktop', 'MyDocuments') { $raices += [Environment]::GetFolderPath($k) }
    $raices += Join-Path $env:USERPROFILE 'Downloads'
    $salta = 'Windows', '$Recycle.Bin', 'System Volume Information', 'ProgramData', 'Users', 'Recovery'
    $hallados = @()
    foreach ($r in $raices) {
        if (-not (Test-Path $r)) { continue }
        $n1 = Get-ChildItem $r -Directory -ErrorAction SilentlyContinue | Where-Object { $salta -notcontains $_.Name }
        foreach ($a in $n1) {
            if (Test-Cliente $a.FullName) { $hallados += $a.FullName; continue }
            foreach ($b in (Get-ChildItem $a.FullName -Directory -ErrorAction SilentlyContinue)) {
                if (Test-Cliente $b.FullName) { $hallados += $b.FullName }
            }
        }
    }
    $hallados = $hallados | Select-Object -Unique
    $best = $hallados | Where-Object { (Get-WowVersion $_) -like '3.3.5*' } | Select-Object -First 1
    if ($best) { return $best }
    $hallados | Select-Object -First 1
}
function Select-Cliente([string]$actual) {
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = 'Elige la carpeta de World of Warcraft 3.3.5a (la que contiene Wow.exe)'
    $dlg.ShowNewFolderButton = $false
    if ($actual) { $dlg.SelectedPath = $actual }
    while ($dlg.ShowDialog() -eq 'OK') {
        if (Test-Cliente $dlg.SelectedPath) { return $dlg.SelectedPath }
        Show-Error 'En esa carpeta no hay Wow.exe ni carpeta Data. Elige la carpeta principal del juego.'
    }
    $null
}
function Get-Locale([string]$cli) {
    $cfg = Join-Path $cli 'WTF\Config.wtf'
    if (Test-Path $cfg) {
        $m = Select-String -Path $cfg -Pattern '^SET locale "(\w{4})"' | Select-Object -First 1
        if ($m -and (Test-Path (Join-Path $cli "Data\$($m.Matches[0].Groups[1].Value)"))) { return $m.Matches[0].Groups[1].Value }
    }
    $d = Get-ChildItem (Join-Path $cli 'Data') -Directory | Where-Object { $_.Name -cmatch '^[a-z]{2}[A-Z]{2}$' } |
        Sort-Object { -not (Test-Path (Join-Path $_.FullName 'realmlist.wtf')) } | Select-Object -First 1
    if ($d) { $d.Name } else { 'enUS' }
}

# ---------- arte del juego (se extrae del cliente del usuario, nunca se distribuye) ----------
function Get-MpqOrden([string]$dir, [string]$loc) {
    $prio = @{ "locale-$loc" = 1; "expansion-locale-$loc" = 2; "lichking-locale-$loc" = 3; "patch-$loc" = 4; "patch-$loc-2" = 5; "patch-$loc-3" = 6 }
    Get-ChildItem $dir -Filter *.mpq -ErrorAction SilentlyContinue | Sort-Object @{ e = {
            $b = $_.BaseName.ToLower(); $k = $prio.Keys | Where-Object { $_.ToLower() -eq $b } | Select-Object -First 1
            if ($k) { $prio[$k] } elseif ($b -like 'patch-*') { 10 } else { 0 } } }, Name -Descending
}
function New-Respaldo([string]$tipo, [string]$ruta) {
    # Imagen de reemplazo si el cliente no tiene la textura
    if ($tipo -eq 'fondo') {
        $bmp = New-Object System.Drawing.Bitmap 1280, 720
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $br = New-Object System.Drawing.Drawing2D.LinearGradientBrush (New-Object System.Drawing.Point 0, 0), (New-Object System.Drawing.Point 1280, 720), ([System.Drawing.Color]::FromArgb(255, 18, 32, 52)), ([System.Drawing.Color]::FromArgb(255, 4, 6, 12))
        $g.FillRectangle($br, 0, 0, 1280, 720); $g.Dispose()
        $bmp.Save($ruta, [System.Drawing.Imaging.ImageFormat]::Jpeg); $bmp.Dispose(); return
    }
    $bmp = New-Object System.Drawing.Bitmap 148, 48
    $g = [System.Drawing.Graphics]::FromImage($bmp); $g.SmoothingMode = 'AntiAlias'
    $rojo = switch ($tipo) { 'boton-highlight' { 0 } 'boton-down' { 90 } default { 130 } }
    $a = if ($tipo -eq 'boton-highlight') { 70 } else { 255 }
    $g.FillRectangle((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb($a, $rojo + 40, 12, 10))), 4, 6, 140, 34)
    $g.DrawRectangle((New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(255, 200, 160, 70)), 2), 4, 6, 140, 34)
    $g.Dispose(); $bmp.Save($ruta, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
}
function Update-Assets([string]$cli, [string]$loc) {
    $marca = Join-Path $Assets 'origen.txt'
    $firma = "$VersionAssets|$cli|$loc"
    $nec = 'fondo.jpg', 'boton-up.png', 'boton-highlight.png', 'boton-down.png'
    if ((Test-Path $marca) -and ((Get-Content $marca -Raw).Trim() -eq $firma) -and -not ($nec | Where-Object { -not (Test-Path (Join-Path $Assets $_)) })) { return }

    New-Item -ItemType Directory -Force $Assets | Out-Null
    $log = New-Object System.Collections.ArrayList
    if (-not ('MpqArchive' -as [type])) { Add-Type -Path (Join-Path $Src 'MpqLite.cs') -ReferencedAssemblies System.Drawing }
    $mpqs = @()
    foreach ($f in (Get-MpqOrden (Join-Path $cli "Data\$loc") $loc)) {
        try { $mpqs += New-Object MpqArchive $f.FullName } catch { [void]$log.Add("No se pudo abrir $($f.Name): $($_.Exception.Message)") }
    }
    function Get-Archivo([string[]]$nombres) {
        foreach ($n in $nombres) { foreach ($m in $mpqs) {
                try { if ($m.Contains($n)) { $d = $m.Read($n); if ($d) { return , $d } } }
                catch { [void]$log.Add("$n en $([IO.Path]::GetFileName($m.Path)): $($_.Exception.Message)") } } }
        $null
    }
    try {
        foreach ($fuente in 'FRIZQT__.TTF', 'MORPHEUS.TTF') {
            $d = Get-Archivo @("Fonts\$fuente")
            $dest = Join-Path $Assets $fuente
            if (-not $d) { [void]$log.Add("Falta fuente $fuente"); continue }
            # Windows puede tener la fuente bloqueada en cache; si ya es igual no hace falta reescribirla
            if ((Test-Path $dest) -and (Get-Item $dest).Length -eq $d.Length) { continue }
            try { [IO.File]::WriteAllBytes($dest, $d) } catch { [void]$log.Add("Fuente ${fuente}: $($_.Exception.Message)") }
        }
        # Fondo: pantalla de carga panoramica de Rasganorte (o la que exista)
        $ruta = Join-Path $Assets 'fondo.jpg'
        $d = Get-Archivo @('Interface\Glues\LoadingScreens\LoadScreenNorthrendWide.blp', 'Interface\Glues\LoadingScreens\LoadScreenNorthrend.blp', 'Interface\Glues\LoadingScreens\LoadScreenEasternKingdomWide.blp')
        try {
            if (-not $d) { throw 'no hay pantalla de carga' }
            $src = [Blp]::Decode($d)
            $bmp = New-Object System.Drawing.Bitmap 1280, 720
            $g = [System.Drawing.Graphics]::FromImage($bmp); $g.InterpolationMode = 'HighQualityBicubic'
            $g.DrawImage($src, 0, 0, 1280, 720); $g.Dispose(); $src.Dispose()
            $bmp.Save($ruta, [System.Drawing.Imaging.ImageFormat]::Jpeg); $bmp.Dispose()
        } catch { [void]$log.Add("Fondo: $($_.Exception.Message)"); New-Respaldo 'fondo' $ruta }
        # Boton rojo de la pantalla de login (el dibujo ocupa 148x48 de la textura)
        foreach ($t in 'Up', 'Highlight', 'Down') {
            $ruta = Join-Path $Assets "boton-$($t.ToLower()).png"
            try {
                $d = Get-Archivo @("Interface\GLUES\COMMON\Glue-Panel-Button-$t.blp")
                if (-not $d) { throw 'no encontrado' }
                $src = [Blp]::Decode($d)
                $bmp = $src.Clone((New-Object System.Drawing.Rectangle 0, 0, 148, 48), $src.PixelFormat)
                $bmp.Save($ruta, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose(); $src.Dispose()
            } catch { [void]$log.Add("Boton ${t}: $($_.Exception.Message)"); New-Respaldo "boton-$($t.ToLower())" $ruta }
        }
    } finally { foreach ($m in $mpqs) { $m.Dispose() } }
    Set-Content -Path (Join-Path $Assets 'extraccion.log') -Value ($(if ($log) { $log } else { 'OK' })) -Encoding UTF8
    Set-Content -Path $marca -Value $firma -Encoding UTF8
}

# ---------- reinos ----------
if (-not ('Reino' -as [type])) {
Add-Type -TypeDefinition @'
using System.ComponentModel;
public class Reino : INotifyPropertyChanged {
    public event PropertyChangedEventHandler PropertyChanged;
    void N(string p) { if (PropertyChanged != null) PropertyChanged(this, new PropertyChangedEventArgs(p)); }
    public string Nombre { get; set; }
    public string Dir { get; set; }
    string e = "..."; public string Estado { get { return e; } set { e = value; N("Estado"); } }
    string c = "#FF8A8A8A"; public string Color { get { return c; } set { c = value; N("Color"); } }
}
'@
}
function Read-Reinos {
    if (-not (Test-Path $Lista) -and (Test-Path $Ejemplo)) { Copy-Item $Ejemplo $Lista }
    $r = New-Object System.Collections.ObjectModel.ObservableCollection[Reino]
    if (Test-Path $Lista) {
        foreach ($l in Get-Content $Lista -Encoding UTF8) {
            if ($l -match '^\s*#' -or $l -notmatch '=') { continue }
            $p = $l.Split('=', 2); $o = New-Object Reino
            $o.Nombre = $p[0].Trim(); $o.Dir = $p[1].Trim(); $r.Add($o)
        }
    }
    , $r
}
function Save-Reinos($reinos) {
    $out = @('# Un servidor por linea:  Nombre = direccion[:puerto]', '# Lineas con # se ignoran.')
    foreach ($x in $reinos) { $out += ('{0} = {1}' -f $x.Nombre, $x.Dir) }
    Set-Content -Path $Lista -Value $out -Encoding UTF8
}

# ---------- realmlist ----------
function Set-Rutas([string]$cli) {
    $script:Cli       = $cli
    $script:Locale    = Get-Locale $cli
    $script:Realmlist = Join-Path $cli "Data\$($script:Locale)\realmlist.wtf"
    $script:Config    = Join-Path $cli 'WTF\Config.wtf'
    $script:WowExe    = Join-Path $cli 'Wow.exe'
    $script:Respaldo  = Join-Path $Aqui ('respaldo\' + ((Split-Path $cli -Leaf) -replace '[^\w\.\- ]', '_'))
}
function Get-RealmActual {
    if (Test-Path $script:Realmlist) {
        $m = Select-String -Path $script:Realmlist -Pattern '^\s*set\s+realmlist\s+(\S+)' | Select-Object -First 1
        if ($m) { return $m.Matches[0].Groups[1].Value }
    }
    $null
}
function Set-Realm([string]$dir) {
    # Respaldo unico de los archivos originales antes del primer cambio
    if (-not (Test-Path $script:Respaldo)) {
        New-Item -ItemType Directory -Force $script:Respaldo | Out-Null
        if (Test-Path $script:Realmlist) { Copy-Item $script:Realmlist $script:Respaldo }
        if (Test-Path $script:Config) { Copy-Item $script:Config $script:Respaldo }
    }
    Set-Content -Path $script:Realmlist -Value "set realmlist $dir" -Encoding ASCII
    # Config.wtf tambien guarda realmList y si no se cambia puede ganar el anterior
    if (Test-Path $script:Config) {
        $cfg = @(Get-Content $script:Config)
        if ($cfg -match '^SET realmList ') { $cfg = $cfg -replace '^SET realmList .*$', "SET realmList `"$dir`"" }
        else { $cfg += "SET realmList `"$dir`"" }
        Set-Content -Path $script:Config -Value $cfg -Encoding ASCII
    }
}

# ---------- arranque ----------
$cli = $Cliente
if (-not (Test-Cliente $cli)) { $cli = Get-Pref 'cliente' }
if (-not (Test-Cliente $cli)) { $cli = Find-Cliente }
if (-not (Test-Cliente $cli) -and -not $Captura) { $cli = Select-Cliente $null }
if (-not (Test-Cliente $cli)) { Show-Error 'No se encontro World of Warcraft. Vuelve a abrir el lanzador y elige la carpeta del juego.'; return }
if (-not $Cliente) { Set-Pref 'cliente' $cli }
Set-Rutas $cli
try { Update-Assets $cli $script:Locale } catch { Show-Error "No se pudo preparar el arte del juego:`n$($_.Exception.Message)" }

# ---------- ventana ----------
$base = ([Uri]($Assets + '\')).AbsoluteUri
$xamlText = (Get-Content (Join-Path $Src 'Lanzador.xaml') -Raw -Encoding UTF8).Replace('{ASSETS}', $base)
$win = [Windows.Markup.XamlReader]::Parse($xamlText)
function C([string]$n) { $win.FindName($n) }
$Lst = C 'Lista'; $TxtActual = C 'TxtActual'; $TxtVersion = C 'TxtVersion'; $Aviso = C 'Aviso'; $TxtAviso = C 'TxtAviso'
$PanelNuevo = C 'PanelNuevo'; $TxtNombre = C 'TxtNombre'; $TxtDir = C 'TxtDir'; $Chk = C 'ChkCerrar'

function Update-Cabecera {
    try { $win.Icon = [System.Windows.Interop.Imaging]::CreateBitmapSourceFromHIcon(
            ([System.Drawing.Icon]::ExtractAssociatedIcon($script:WowExe)).Handle,
            [System.Windows.Int32Rect]::Empty, [System.Windows.Media.Imaging.BitmapSizeOptions]::FromEmptyOptions()) } catch {}
    $v = Get-WowVersion $script:Cli
    $TxtVersion.Text = "WoW $v ($($script:Locale))  -  $($script:Cli)"
}

$script:reinos = Read-Reinos
$Lst.ItemsSource = $script:reinos
$Chk.IsChecked = ((Get-Pref 'cerrar') -eq '1')

function Update-Actual {
    $act = Get-RealmActual
    $n = $script:reinos | Where-Object { $_.Dir -eq $act } | Select-Object -First 1
    $TxtActual.Text = if ($n) { "$($n.Nombre)  -  $act" } elseif ($act) { $act } else { '(sin realmlist)' }
}
function Select-Inicial {
    $ult = Get-Pref 'ultimo'; $act = Get-RealmActual
    $sel = $script:reinos | Where-Object { $_.Nombre -eq $ult } | Select-Object -First 1
    if (-not $sel) { $sel = $script:reinos | Where-Object { $_.Dir -eq $act } | Select-Object -First 1 }
    if (-not $sel -and $script:reinos.Count) { $sel = $script:reinos[0] }
    $Lst.SelectedItem = $sel
}
function Show-Aviso([string]$t) {
    $TxtAviso.Text = $t
    $a = New-Object System.Windows.Media.Animation.DoubleAnimationUsingKeyFrames
    $a.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame 1, ([TimeSpan]::FromMilliseconds(200))))
    $a.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame 1, ([TimeSpan]::FromMilliseconds(2600))))
    $a.KeyFrames.Add((New-Object System.Windows.Media.Animation.LinearDoubleKeyFrame 0, ([TimeSpan]::FromMilliseconds(3200))))
    $Aviso.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $a)
}

# Estado: intenta abrir conexion TCP al puerto de login (3724 por defecto)
$script:pruebas = @()
$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(250)
$timer.Add_Tick({
    $quedan = 0
    foreach ($p in $script:pruebas) {
        if ($p.Hecho) { continue }
        if ($p.Tarea.IsCompleted) {
            $ok = ($p.Tarea.Status -eq 'RanToCompletion' -and $p.Cliente.Connected)
            $p.Reino.Estado = if ($ok) { "En l${iA}nea" } else { 'Sin respuesta' }
            $p.Reino.Color  = if ($ok) { $Verde } else { $Rojo }
            $p.Hecho = $true; $p.Cliente.Close()
        } elseif (((Get-Date) - $p.Inicio).TotalSeconds -gt 4) {
            $p.Reino.Estado = 'Sin respuesta'; $p.Reino.Color = $Rojo; $p.Hecho = $true; $p.Cliente.Close()
        } else { $quedan++ }
    }
    if (-not $quedan) { $timer.Stop() }
})
function Test-Reinos {
    $script:pruebas = @()
    foreach ($r in $script:reinos) {
        $r.Estado = '...'; $r.Color = $Gris
        $h = $r.Dir; $port = 3724
        if ($h -match '^(.+):(\d+)$') { $h = $Matches[1]; $port = [int]$Matches[2] }
        $c = New-Object System.Net.Sockets.TcpClient
        try { $t = $c.ConnectAsync($h, $port) } catch { $t = [System.Threading.Tasks.Task]::FromResult(0); $c.Close() }
        $script:pruebas += [pscustomobject]@{ Reino = $r; Cliente = $c; Tarea = $t; Inicio = Get-Date; Hecho = $false }
    }
    $timer.Start()
}

# ---------- eventos ----------
(C 'BarraTitulo').Add_MouseLeftButtonDown({ $win.DragMove() })
(C 'BtnCerrar').Add_Click({ $win.Close() })
(C 'BtnMin').Add_Click({ $win.WindowState = 'Minimized' })
(C 'BtnComprobar').Add_Click({ Test-Reinos })
$Chk.Add_Click({ Set-Pref 'cerrar' ($(if ($Chk.IsChecked) { '1' } else { '0' })) })

(C 'BtnAnadir').Add_Click({ $TxtNombre.Text = ''; $TxtDir.Text = ''; $PanelNuevo.Visibility = 'Visible'; $TxtNombre.Focus() | Out-Null })
(C 'BtnCancelarNuevo').Add_Click({ $PanelNuevo.Visibility = 'Collapsed' })
(C 'BtnGuardarNuevo').Add_Click({
    $n = $TxtNombre.Text.Trim(); $d = $TxtDir.Text.Trim()
    if (-not $n -or -not $d -or $n.Contains('=') -or $d -match '\s') { Show-Aviso 'Escribe un nombre y una direccion validos'; return }
    $o = New-Object Reino; $o.Nombre = $n; $o.Dir = $d
    $script:reinos.Add($o); Save-Reinos $script:reinos
    $PanelNuevo.Visibility = 'Collapsed'; $Lst.SelectedItem = $o; Test-Reinos
    Show-Aviso "Reino $n agregado"
})
(C 'BtnQuitar').Add_Click({
    $s = $Lst.SelectedItem; if (-not $s) { return }
    $r = [System.Windows.MessageBox]::Show("Quitar $($s.Nombre) de la lista?", 'Selector de Reinos', 'YesNo', 'Question')
    if ($r -ne 'Yes') { return }
    [void]$script:reinos.Remove($s); Save-Reinos $script:reinos; Select-Inicial
})
(C 'BtnCarpeta').Add_Click({
    $n = Select-Cliente $script:Cli
    if (-not $n -or $n -eq $script:Cli) { return }
    Set-Pref 'cliente' $n; Set-Rutas $n
    try { Update-Assets $n $script:Locale } catch {}
    Update-Cabecera; Update-Actual
    Show-Aviso 'Carpeta cambiada (el arte nuevo se vera al reabrir)'
})
(C 'BtnAcceso').Add_Click({
    try {
        $lnk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Lanzador WoW.lnk'
        $w = New-Object -ComObject WScript.Shell; $l = $w.CreateShortcut($lnk)
        $l.TargetPath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $l.Arguments = "-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$(Join-Path $Aqui 'Lanzador.ps1')`""
        $l.WorkingDirectory = $Aqui; $l.IconLocation = "$($script:WowExe),0"; $l.Description = 'Selector de Reinos WoW 3.3.5a'
        $l.Save(); Show-Aviso 'Acceso directo creado en el escritorio'
    } catch { Show-Error "No se pudo crear el acceso directo:`n$($_.Exception.Message)" }
})

$jugar = {
    $s = $Lst.SelectedItem
    if (-not $s) { Show-Aviso 'Elige un reino primero'; return }
    try {
        Set-Realm $s.Dir
        Set-Pref 'ultimo' $s.Nombre
        Start-Process -FilePath $script:WowExe -WorkingDirectory $script:Cli
        Update-Actual
        if ($Chk.IsChecked) { $win.Close() } else { Show-Aviso "Entrando a $($s.Nombre)..." }
    } catch { Show-Error "No se pudo iniciar:`n$($_.Exception.Message)" }
}
(C 'BtnJugar').Add_Click($jugar)
$Lst.Add_MouseDoubleClick($jugar)
$win.Add_KeyDown({ if ($_.Key -eq 'Return' -and $PanelNuevo.Visibility -ne 'Visible') { & $jugar } })

Update-Cabecera
Update-Actual
Select-Inicial

if ($Captura) {
    # Modo prueba: dibuja la ventana en un PNG sin tocar el cliente
    $win.WindowStartupLocation = 'Manual'; $win.Left = -3000; $win.ShowInTaskbar = $false
    $win.Add_ContentRendered({
        $win.Dispatcher.Invoke([action] {}, 'ApplicationIdle')
        $rtb = New-Object System.Windows.Media.Imaging.RenderTargetBitmap 1100, 640, 96, 96, ([System.Windows.Media.PixelFormats]::Pbgra32)
        $rtb.Render($win.Content)
        $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
        $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($rtb))
        $fs = [IO.File]::Create($Captura); $enc.Save($fs); $fs.Close(); $win.Close()
    })
    [void]$win.ShowDialog(); return
}

$win.Add_ContentRendered({ Test-Reinos })
[void]$win.ShowDialog()
