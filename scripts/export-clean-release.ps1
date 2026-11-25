# Exports clean, git-history-free distribution packages from this single repository into dist/:
#   1. dist/keenchat-live-chat-wp-v1.0.0.zip   (WordPress.org Plugin Directory package)
#   2. dist/keenchat-pro-source-v1.0.0.zip     (Clean self-hosted Pro source bundle, zero .git/internal files)
#   3. dist/keenchat-lite-github/              (Clean EDITION=lite snapshot for public GitHub)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$DistRoot = Join-Path $RepoRoot "dist"

if (Test-Path $DistRoot) {
    Remove-Item -Recurse -Force $DistRoot
}
New-Item -ItemType Directory -Path $DistRoot | Out-Null

# 1. WordPress.org Plugin ZIP
$WpSrc = Join-Path $RepoRoot "integrations\wordpress\keenchat-live-chat"
$WpStage = Join-Path $DistRoot "_wp_stage\keenchat-live-chat"
New-Item -ItemType Directory -Path $WpStage -Force | Out-Null
Copy-Item -Recurse -Force "$WpSrc\*" $WpStage
$WpZip = Join-Path $DistRoot "keenchat-live-chat-wp-v1.0.0.zip"
Compress-Archive -Path $WpStage -DestinationPath $WpZip -Force
Remove-Item -Recurse -Force (Join-Path $DistRoot "_wp_stage")
Write-Host "[1/3] Exported WordPress plugin: $WpZip"

function Copy-SanitizedRepo([string]$Destination) {
    New-Item -ItemType Directory -Path $Destination -Force | Out-Null
    $rc = & robocopy $RepoRoot $Destination /E /NFL /NDL /NJH /NJS /NC /NS /NP `
        /XD ".git" ".cursor" ".idea" ".local-deploy" ".local-static" ".workbuddy-ai" "sql-migrations" "dist" "node_modules" ".dart_tool" "build" "isolated" ".gradle" `
        /XF ".fvmrc" "*.iml" ".env"
    if ($LASTEXITCODE -ge 8) {
        throw "robocopy failed with exit code $LASTEXITCODE"
    }
    $WebBuildSrc = Join-Path $RepoRoot "apps\agent_console\build\web"
    $WebBuildDst = Join-Path $Destination "apps\agent_console\build\web"
    if (Test-Path $WebBuildSrc) {
        New-Item -ItemType Directory -Path $WebBuildDst -Force | Out-Null
        $rc2 = & robocopy $WebBuildSrc $WebBuildDst /E /NFL /NDL /NJH /NJS /NC /NS /NP
        if ($LASTEXITCODE -ge 8) {
            throw "robocopy web build failed with exit code $LASTEXITCODE"
        }
    }
}

# 2. Pro Commercial Source Bundle (.zip)
$ProStageRoot = Join-Path $DistRoot "_pro_stage"
$ProDir = Join-Path $ProStageRoot "keenchat-pro"
Copy-SanitizedRepo $ProDir
$ProZip = Join-Path $DistRoot "keenchat-pro-source-v1.0.0.zip"
Compress-Archive -Path $ProDir -DestinationPath $ProZip -Force
Remove-Item -Recurse -Force $ProStageRoot
Write-Host "[2/3] Exported Pro source bundle: $ProZip"

# 3. Lite Public GitHub Snapshot
$LiteDir = Join-Path $DistRoot "keenchat-lite-github"
Copy-SanitizedRepo $LiteDir
$LiteEnv = Join-Path $LiteDir ".env.example"
if (Test-Path $LiteEnv) {
    (Get-Content $LiteEnv -Raw).Replace("EDITION=pro", "EDITION=lite") | Set-Content -NoNewline -Encoding UTF8 $LiteEnv
}
Write-Host "[3/3] Exported clean GitHub Lite directory: $LiteDir"
