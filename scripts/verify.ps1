param(
    [switch]$SimOnly
)

$ErrorActionPreference = 'Stop'

$RootDir = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
Set-Location $RootDir

$GodotVersion = '4.8-stable'
$ToolsDir = Join-Path $RootDir 'tools\godot'
$GodotConsole = Join-Path $ToolsDir ("Godot_v{0}_win64_console.exe" -f $GodotVersion)
$GodotGui = Join-Path $ToolsDir ("Godot_v{0}_win64.exe" -f $GodotVersion)
$GodotZipUrl = ("https://github.com/godotengine/godot/releases/download/{0}/Godot_v{0}_win64.exe.zip" -f $GodotVersion)

$GodotBin = $null
if (Test-Path $GodotConsole) {
    $GodotBin = $GodotConsole
} elseif (Test-Path $GodotGui) {
    $GodotBin = $GodotGui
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
    Write-Host ("[SETUP] Godot {0} not found. Installing into tools\godot\ ..." -f $GodotVersion)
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
    if (Test-Path $GodotConsole) {
        $GodotBin = $GodotConsole
    } elseif (Test-Path $GodotGui) {
        $GodotBin = $GodotGui
    } else {
        $FoundExe = Get-ChildItem -Path $ToolsDir -Filter '*console.exe' | Select-Object -First 1
        if (-not $FoundExe) {
            $FoundExe = Get-ChildItem -Path $ToolsDir -Filter '*.exe' | Select-Object -First 1
        }
        if (-not $FoundExe) {
            throw 'Failed to locate Godot executable after extracting zip.'
        }
        $GodotBin = $FoundExe.FullName
    }
}

$VerOutput = & $GodotBin --headless --version
if ($LASTEXITCODE -ne 0) {
    throw ("Godot --version failed with exit code {0}" -f $LASTEXITCODE)
}
Write-Host ("[GODOT] Using: {0} ({1})" -f $GodotBin, ($VerOutput | Select-Object -First 1))

Write-Host '=== STAGE 1: Architecture Purity & Static/Parse Check ==='
$ForbiddenPattern = '\b(Node2D|CanvasItem|Control|RenderingServer|SceneTree|Viewport|Input)\b|\b(randf|randi|randomize|randfn|randf_range|randi_range)\s*\('
$SimFiles = Get-ChildItem -Path (Join-Path $RootDir 'src\sim') -Filter '*.gd'
$PurityFailures = @()
foreach ($File in $SimFiles) {
    $Lines = Get-Content -Path $File.FullName
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $CodePart = ($Lines[$i] -split '#', 2)[0]
        if ($CodePart -match $ForbiddenPattern) {
            $PurityFailures += ("{0}:{1}: forbidden sim reference '{2}'" -f $File.Name, ($i + 1), $Matches[0])
        }
    }
}
if ($PurityFailures.Count -gt 0) {
    foreach ($Err in $PurityFailures) {
        Write-Error $Err
    }
    throw 'Architecture purity check failed.'
}
Write-Host '[PURITY] src/sim/ has zero rendering, Node, Input, or global RNG calls.'

& $GodotBin --headless --audio-driver Dummy --path $RootDir --import --quit | Out-Null
if ($LASTEXITCODE -ne 0) {
    throw ("Godot --import failed with exit code {0}" -f $LASTEXITCODE)
}

& $GodotBin --headless --audio-driver Dummy --path $RootDir --script tests/static_check.gd --quit
if ($LASTEXITCODE -ne 0) {
    throw ("Stage 1 static_check.gd failed with exit code {0}" -f $LASTEXITCODE)
}

Write-Host '=== STAGE 2: Headless Simulation Test Suite ==='
& $GodotBin --headless --audio-driver Dummy --path $RootDir --script tests/run_sim_tests.gd --quit
if ($LASTEXITCODE -ne 0) {
    throw ("Stage 2 run_sim_tests.gd failed with exit code {0}" -f $LASTEXITCODE)
}

if ($SimOnly) {
    Write-Host '=== SIM-ONLY VERIFY PASSED ==='
    exit 0
}

Write-Host '=== STAGE 3: Render Smoke Check & Screenshot Verification ==='
$ArtifactDir = Join-Path $RootDir '.artifacts\verify'
if (Test-Path $ArtifactDir) {
    Remove-Item -Recurse -Force $ArtifactDir
}
New-Item -ItemType Directory -Force -Path $ArtifactDir | Out-Null

& $GodotBin --rendering-driver opengl3 --audio-driver Dummy --path $RootDir -- --smoke-verify
if ($LASTEXITCODE -ne 0) {
    throw ("Stage 3 smoke render failed with exit code {0}" -f $LASTEXITCODE)
}

Add-Type -AssemblyName System.Drawing
$RequiredShots = @(
    '01_char_create.png',
    '02_outpost_overworld.png',
    '03_combat_spell.png',
    '04_forge_ui.png'
)
foreach ($Shot in $RequiredShots) {
    $ShotPath = Join-Path $ArtifactDir $Shot
    if (-not (Test-Path $ShotPath)) {
        throw ("Missing required screenshot: {0}" -f $ShotPath)
    }
    $Info = Get-Item $ShotPath
    if ($Info.Length -lt 5000) {
        throw ("Screenshot suspiciously tiny ({0} bytes): {1}" -f $Info.Length, $ShotPath)
    }
    $Bmp = [System.Drawing.Bitmap]::new($ShotPath)
    try {
        if ($Bmp.Width -lt 1280 -or $Bmp.Height -lt 720) {
            throw ("{0}: resolution {1}x{2} below 1280x720" -f $Shot, $Bmp.Width, $Bmp.Height)
        }
        $Samples = New-Object System.Collections.Generic.List[double]
        $Buckets = New-Object System.Collections.Generic.HashSet[string]
        $StepX = [Math]::Max(1, [int]($Bmp.Width / 64))
        $StepY = [Math]::Max(1, [int]($Bmp.Height / 36))
        for ($y = 0; $y -lt $Bmp.Height; $y += $StepY) {
            for ($x = 0; $x -lt $Bmp.Width; $x += $StepX) {
                $px = $Bmp.GetPixel($x, $y)
                $lum = (0.299 * $px.R) + (0.587 * $px.G) + (0.114 * $px.B)
                $Samples.Add($lum)
                $key = "{0}_{1}_{2}" -f ($px.R -shr 4), ($px.G -shr 4), ($px.B -shr 4)
                $null = $Buckets.Add($key)
            }
        }
        $Mean = 0.0
        foreach ($v in $Samples) { $Mean += $v }
        $Mean /= [Math]::Max(1, $Samples.Count)
        $Var = 0.0
        foreach ($v in $Samples) {
            $d = $v - $Mean
            $Var += ($d * $d)
        }
        $StdDev = [Math]::Sqrt($Var / [Math]::Max(1, $Samples.Count))
        Write-Host ("[SCREENSHOT] {0}: {1}x{2}, bytes={3}, lum_stddev={4:N2}, color_buckets={5}" -f $Shot, $Bmp.Width, $Bmp.Height, $Info.Length, $StdDev, $Buckets.Count)
        if ($StdDev -lt 6.0 -or $Buckets.Count -lt 10) {
            throw ("{0}: appears blank or flat (lum_stddev={1:N2}, buckets={2})" -f $Shot, $StdDev, $Buckets.Count)
        }
    } finally {
        $Bmp.Dispose()
    }
}

Write-Host '=== ALL VERIFICATION STAGES PASSED ==='
