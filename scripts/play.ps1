$ErrorActionPreference = 'Stop'

$RootDir = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
Set-Location $RootDir

$GodotVersion = '4.8-stable'
$ToolsDir = Join-Path $RootDir 'tools\godot'
$GodotGui = Join-Path $ToolsDir ("Godot_v{0}_win64.exe" -f $GodotVersion)
$GodotConsole = Join-Path $ToolsDir ("Godot_v{0}_win64_console.exe" -f $GodotVersion)
$GodotZipUrl = ("https://github.com/godotengine/godot/releases/download/{0}/Godot_v{0}_win64.exe.zip" -f $GodotVersion)

$GodotBin = $null
if (Test-Path $GodotGui) {
    $GodotBin = $GodotGui
} elseif (Test-Path $GodotConsole) {
    $GodotBin = $GodotConsole
} else {
    $CmdGodot = Get-Command godot4 -ErrorAction SilentlyContinue
    if (-not $CmdGodot) {
        $CmdGodot = Get-Command godot -ErrorAction SilentlyContinue
    }
    if ($CmdGodot) {
        $GodotBin = $CmdGodot.Source
    }
}

if (-not $GodotBin) {
    Write-Host ("[SETUP] Downloading Godot {0} for Windows into tools\godot\ ..." -f $GodotVersion)
    New-Item -ItemType Directory -Force -Path $ToolsDir | Out-Null
    $ZipPath = Join-Path $ToolsDir 'godot_win64.zip'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $OldProgress = $ProgressPreference
    $ProgressPreference = 'SilentlyContinue'
    try {
        Invoke-WebRequest -Uri $GodotZipUrl -OutFile $ZipPath -UseBasicParsing
    } finally {
        $ProgressPreference = $OldProgress
    }
    Expand-Archive -Path $ZipPath -DestinationPath $ToolsDir -Force
    Remove-Item -Force $ZipPath
    if (Test-Path $GodotGui) {
        $GodotBin = $GodotGui
    } elseif (Test-Path $GodotConsole) {
        $GodotBin = $GodotConsole
    } else {
        $FoundExe = Get-ChildItem -Path $ToolsDir -Filter '*.exe' | Where-Object { $_.Name -notlike '*console*' } | Select-Object -First 1
        if (-not $FoundExe) {
            $FoundExe = Get-ChildItem -Path $ToolsDir -Filter '*.exe' | Select-Object -First 1
        }
        if (-not $FoundExe) {
            throw 'Failed to locate Godot Windows executable after extracting zip.'
        }
        $GodotBin = $FoundExe.FullName
    }
}

$CacheFile = Join-Path $RootDir '.godot\global_script_class_cache.cfg'
if (-not (Test-Path $CacheFile)) {
    $ImportBin = $GodotBin
    if (Test-Path $GodotConsole) {
        $ImportBin = $GodotConsole
    }
    & $ImportBin --headless --audio-driver Dummy --path $RootDir --import --quit | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw ("Godot --import failed with exit code {0}" -f $LASTEXITCODE)
    }
}

& $GodotBin --path $RootDir
if ($LASTEXITCODE -ne 0) {
    throw ("Godot exited with code {0}" -f $LASTEXITCODE)
}
