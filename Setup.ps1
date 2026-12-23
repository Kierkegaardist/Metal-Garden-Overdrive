[CmdletBinding()]
param(
    [ValidateSet('Install','Uninstall')] [string]$Action = 'Install',
    [string]$Game,
    [string]$LoaderZip,
    [switch]$WithLift,
    [switch]$WithColossus,
    [switch]$WithPenitent,
    [switch]$WithRadio
)
$ErrorActionPreference = 'Stop'
$shipping = 'MetalGarden\Binaries\Win64\MetalGarden-Win64-Shipping.exe'
# New-Item, Expand-Archive and Invoke-WebRequest read [ ] in a path as a wildcard, and a games folder may well have them.
function New-Folder($path) { [IO.Directory]::CreateDirectory($path) | Out-Null }
function Find-Game {
    $steam = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath
    if ($steam) {
        $libraries = @($steam)
        foreach ($line in (Get-Content "$steam\steamapps\libraryfolders.vdf" -ErrorAction SilentlyContinue)) {
            if ($line -match '"path"\s+"([^"]+)"') { $libraries += $Matches[1].Replace('\\','\') }
        }
        foreach ($library in ($libraries | Select-Object -Unique)) {
            $folder = "$library\steamapps\common\Metal Garden"
            if (Test-Path -LiteralPath "$folder\$shipping" -PathType Leaf) { return $folder }
        }
    }
    Add-Type -AssemblyName System.Windows.Forms
    $dialog = New-Object Windows.Forms.FolderBrowserDialog
    $dialog.Description = 'Select your Metal Garden folder (the one containing MetalGarden.exe)'
    $dialog.ShowNewFolderButton = $false
    if ($dialog.ShowDialog() -ne 'OK') { throw 'No folder selected.' }
    return $dialog.SelectedPath
}
function Get-Loader($stage) {
    $zip = $LoaderZip
    if (!$zip) {
        $zip = "$stage\loader.zip"
        $ProgressPreference = 'SilentlyContinue'
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Write-Host 'Downloading UE4SS 4.0.0 from its official GitHub release...'
        (New-Object Net.WebClient).DownloadFile('https://github.com/UE4SS-RE/RE-UE4SS/releases/download/v4.0.0/UE4SS_v4.0.0.zip',$zip)
    }
    if ((Get-FileHash -LiteralPath $zip).Hash -ne '251ad0d1381a241750e036f5918cbf2b5d7ec58ebc608cb2dd09d459d0c81e45') {
        throw 'UE4SS archive checksum mismatch. No files installed.'
    }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory((Get-Item -LiteralPath $zip).FullName,$stage)
    # Keep optional console, cheat and debug bindings off on fresh installs.
    'MGOverdrive : 1' | Set-Content -LiteralPath "$stage\ue4ss\Mods\mods.txt" -Encoding ascii
}
if (Get-Process -Name 'MetalGarden','MetalGarden-Win64-Shipping' -ErrorAction SilentlyContinue) {
    throw 'Close Metal Garden first.'
}
if (!$Game) { $Game = Find-Game }
if (!(Test-Path -LiteralPath "$Game\$shipping" -PathType Leaf)) { throw "Metal Garden not found in $Game" }
$Game = (Get-Item -LiteralPath $Game).FullName
$bin = Split-Path -LiteralPath (Get-Item -LiteralPath "$Game\$shipping").FullName
$loader = "$bin\ue4ss"
$proxy = "$bin\dwmapi.dll"
$mod = "$loader\Mods\MGOverdrive"
$receipt = "$mod\overdrive-install.json"
$old = $null
Write-Host "$Action Overdrive in $Game"
if (Test-Path -LiteralPath $mod) {
    if (!(Test-Path -LiteralPath $receipt)) { throw 'Manual MGOverdrive installation found. Back it up and move it out of Mods first.' }
    $old = Get-Content -Raw -LiteralPath $receipt | ConvertFrom-Json
    if ($old.format -ne 1) { throw 'Unknown Overdrive installation format.' }
} elseif ($Action -eq 'Uninstall') { Write-Host 'Already uninstalled.'; return }
$fresh = !(Test-Path -LiteralPath $loader) -and !(Test-Path -LiteralPath $proxy)
if (!$fresh -and (!(Test-Path -LiteralPath "$loader\UE4SS.dll") -or !(Test-Path -LiteralPath $proxy))) {
    throw 'Found a conflicting proxy DLL or incomplete UE4SS installation. No files changed.'
}
if (!$fresh -and $Action -eq 'Install' -and (Select-String -LiteralPath "$loader\Mods\mods.txt" -Pattern '^\s*MGOverdrive\s*:\s*0')) {
    throw 'MGOverdrive is disabled in your mods.txt. Enable it before installing.'
}
$id = [guid]::NewGuid().ToString('N')
$backup = "$bin\Overdrive-Backups\$id"
$stage = "$bin\.overdrive-$id"
$source = "$PSScriptRoot\mods\ue4ss\MGOverdrive\Scripts"
function Set-OverdriveScripts {
    if ($Action -eq 'Uninstall') {
        $removeLoader = $false
        if ($old.owned -and (Get-FileHash -LiteralPath $proxy).Hash -eq $old.proxyHash) {
            $others = Get-ChildItem -LiteralPath "$loader\Mods" -Force | Where-Object { $_.Name -notin $old.stock -and $_.Name -ne 'MGOverdrive' }
            $removeLoader = !$others -and (Get-FileHash -LiteralPath "$loader\Mods\mods.txt").Hash -eq $old.configHash
        }
        New-Folder $backup
        if ($removeLoader) {
            Move-Item -LiteralPath $proxy -Destination $backup
            try { Move-Item -LiteralPath $loader -Destination $backup }
            catch { Move-Item -LiteralPath "$backup\dwmapi.dll" -Destination $proxy; throw }
        } else {
            Move-Item -LiteralPath $mod -Destination $backup
            Write-Host 'Kept the shared or changed UE4SS installation.'
        }
        Write-Host "Overdrive removed. Backup in $backup"
        return
    }
    if (!(Test-Path -LiteralPath "$source\main.lua")) { throw 'Extract the entire Overdrive ZIP first.' }
    New-Folder $stage
    try {
        $meta = @{format=1; owned=$false}
        if ($fresh) {
            Get-Loader $stage
            $meta.owned = $true
            $meta.stock = @(Get-ChildItem -LiteralPath "$stage\ue4ss\Mods" -Force | ForEach-Object { $_.Name })
            $meta.proxyHash = (Get-FileHash -LiteralPath "$stage\dwmapi.dll").Hash
            $meta.configHash = (Get-FileHash -LiteralPath "$stage\ue4ss\Mods\mods.txt").Hash
        } elseif ($old) { $meta = $old }
        $new = "$stage\MGOverdrive"
        New-Folder "$new\Scripts"
        Get-ChildItem -LiteralPath $source -Filter '*.lua' -File | Where-Object Name -ne 'overdrive_test.lua' |
            Copy-Item -Destination "$new\Scripts"
        [IO.File]::WriteAllText("$new\enabled.txt",'')
        if ($WithLift) {
            $foundry = "$new\Scripts\foundry.lua"
            $code = [IO.File]::ReadAllText($foundry)
            if (!$code.Contains('local liftBackend=nil')) { throw 'Unexpected workshop setting.' }
            [IO.File]::WriteAllText($foundry,$code.Replace('local liftBackend=nil',"local liftBackend='blueprint'"))
        }
        foreach ($prop in $newHashes.Keys) {
            $meta | Add-Member -NotePropertyName $prop -NotePropertyValue $newHashes[$prop] -Force
        }
        $meta | ConvertTo-Json | Set-Content -LiteralPath "$new\overdrive-install.json" -Encoding ascii
        if ($fresh) {
            Move-Item -LiteralPath $new -Destination "$stage\ue4ss\Mods"
            Move-Item -LiteralPath "$stage\ue4ss" -Destination $loader
            try { Move-Item -LiteralPath "$stage\dwmapi.dll" -Destination $proxy }
            catch { Move-Item -LiteralPath $loader -Destination "$stage\ue4ss"; throw }
        } else {
            if ($old) {
                New-Folder $backup
                Move-Item -LiteralPath $mod -Destination $backup
                Write-Host "Previous scripts saved in $backup"
            }
            try { Move-Item -LiteralPath $new -Destination $mod }
            catch { if ($old) { Move-Item -LiteralPath "$backup\MGOverdrive" -Destination $mod }; throw }
        }
        Write-Host 'Installed. Launch Metal Garden from Steam and select an Overdrive entry on the main menu.'
    } finally {
        if ([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($stage)) -eq $bin -and
            [IO.Path]::GetFileName($stage) -eq ".overdrive-$id") {
            Remove-Item -LiteralPath $stage -Recurse -Force
        }
    }
}

# Change only the named containers that belong to this installation (Lift, Colossus, Penitent, Radio).
# Restore the previous set if the script or loader installation fails.
$paks = "$Game\MetalGarden\Content\Paks\~mods"
$pakSets = @(
    @{ prefix = 'MGOverdriveLift_P';     folder = "$PSScriptRoot\Lift";     prop = 'liftHashes';     enabled = [bool]$WithLift },
    @{ prefix = 'MGOverdriveColossus_P'; folder = "$PSScriptRoot\Colossus"; prop = 'colossusHashes'; enabled = [bool]$WithColossus },
    @{ prefix = 'MGOverdrivePenitent_P'; folder = "$PSScriptRoot\Penitent"; prop = 'penitentHashes'; enabled = [bool]$WithPenitent },
    @{ prefix = 'MGOverdriveRadio_P';    folder = "$PSScriptRoot\Radio";    prop = 'radioHashes';    enabled = [bool]$WithRadio }
)
$newHashes = @{}
$toCopy = @()
$previous = @()
foreach ($set in $pakSets) {
    $targetHashes = $newHashes[$set.prop] = @{}
    $oldSet = if ($old) { $old.($set.prop) } else { $null }
    foreach ($ext in 'pak','ucas','utoc') {
        $name = "$($set.prefix).$ext"
        if ($oldSet -and $oldSet.$name -and (Test-Path -LiteralPath "$paks\$name")) {
            if ((Get-FileHash -LiteralPath "$paks\$name").Hash -ne $oldSet.$name) {
                throw "Locally modified $name. Back it up and move it out of ~mods first."
            }
            $previous += $name
        } elseif ($set.enabled -and (Test-Path -LiteralPath "$paks\$name")) {
            throw "Unmanaged $name in ~mods. No files changed."
        }
        if ($Action -eq 'Install' -and $set.enabled) {
            $src = "$($set.folder)\$name"
            if (!(Test-Path -LiteralPath $src -PathType Leaf)) {
                throw "Missing package file: $src"
            }
            $h = (Get-FileHash -LiteralPath $src).Hash
            $targetHashes[$name] = $h
            $toCopy += @{ name = $name; src = $src; hash = $h }
        }
    }
}
$written = @()
$saved = @()
try {
    if ($previous.Count) { New-Folder $backup }
    foreach ($name in $previous) {
        Move-Item -LiteralPath "$paks\$name" -Destination $backup
        $saved += $name
    }
    if ($toCopy.Count) {
        New-Folder $paks
        foreach ($item in $toCopy) {
            $written += $item.name
            Copy-Item -LiteralPath $item.src -Destination $paks
            if ((Get-FileHash -LiteralPath "$paks\$($item.name)").Hash -ne $item.hash) { throw "Copy failed for $($item.name)" }
        }
    }
    Set-OverdriveScripts
} catch {
    foreach ($name in $written) {
        if (Test-Path -LiteralPath "$paks\$name") { Remove-Item -LiteralPath "$paks\$name" }
    }
    foreach ($name in $saved) { Move-Item -LiteralPath "$backup\$name" -Destination $paks }
    throw
}
