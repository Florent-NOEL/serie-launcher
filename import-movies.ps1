# import-movies.ps1 — Import et organisation de fichiers films vers la bibliothèque Plex

$ConfigPath = "$PSScriptRoot\config.json"

function Get-MovieConfig {
    if (-not (Test-Path $ConfigPath)) {
        throw "Fichier de configuration introuvable : $ConfigPath"
    }
    $cfg = Get-Content $ConfigPath -Raw | ConvertFrom-Json
    if (-not $cfg.MoviesTarget) {
        throw "MoviesTarget non défini dans config.json. Ajoutez la clé 'MoviesTarget' avec le chemin de votre bibliothèque films Plex."
    }
    return $cfg
}

function Import-MovieFile {
    <#
    .SYNOPSIS
        Importe un fichier film vers la bibliothèque Plex cible.

    .PARAMETER SourceFile
        Chemin complet vers le fichier vidéo source.

    .PARAMETER MovieName
        Nom exact du film (ex : "Inception", "The Dark Knight").

    .PARAMETER Year
        Année de sortie du film (ex : 2010).

    .PARAMETER Move
        Déplace le fichier au lieu de le copier.

    .PARAMETER Overwrite
        Écrase le fichier si il existe déjà en destination.

    .PARAMETER WhatIf
        Affiche le plan sans effectuer de modifications.

    .EXAMPLE
        Import-MovieFile -SourceFile "C:\Downloads\inception.mkv" -MovieName "Inception" -Year 2010
        Import-MovieFile -SourceFile "C:\Downloads\inception.mkv" -MovieName "Inception" -Year 2010 -Move
        Import-MovieFile -SourceFile "C:\Downloads\inception.mkv" -MovieName "Inception" -Year 2010 -WhatIf
    #>
    param(
        [Parameter(Mandatory)][string]$SourceFile,
        [Parameter(Mandatory)][string]$MovieName,
        [Parameter(Mandatory)][int]$Year,
        [switch]$Move,
        [switch]$Overwrite,
        [switch]$WhatIf
    )

    $config = Get-MovieConfig

    if (-not (Test-Path -LiteralPath $SourceFile)) {
        throw "Fichier source introuvable : $SourceFile"
    }

    $extensions = if ($config.VideoExtensions) { $config.VideoExtensions } else { @('.mkv', '.mp4', '.avi', '.m4v') }
    $ext = [System.IO.Path]::GetExtension($SourceFile)

    if ($ext -notin $extensions) {
        throw "Extension non supportée : $ext. Extensions acceptées : $($extensions -join ', ')"
    }

    $folderName = "$MovieName ($Year)"
    $fileName   = "$folderName$ext"
    $destDir    = Join-Path $config.MoviesTarget $folderName
    $destFile   = Join-Path $destDir $fileName
    $action     = if ($Move) { "Déplacé" } else { "Copié" }
    $exists     = Test-Path -LiteralPath $destFile

    Write-Host "`nPlan d'import pour '$folderName' :" -ForegroundColor Cyan
    $marker = if ($exists) { " [EXISTE]" } else { "" }
    $color  = if ($exists) { 'Yellow' } else { 'White' }
    Write-Host ("  {0,-45}  ->  {1}{2}" -f (Split-Path $SourceFile -Leaf), $destFile, $marker) -ForegroundColor $color

    if ($exists) {
        if (-not $Overwrite) {
            Write-Host "Fichier déjà présent. Utilisez -Overwrite pour l'écraser." -ForegroundColor Yellow
        } else {
            Write-Host "Fichier existant sera écrasé (-Overwrite activé)." -ForegroundColor Yellow
        }
    }

    if ($WhatIf) {
        Write-Host "`n[WhatIf] Aucune modification effectuée." -ForegroundColor Yellow
        return
    }

    if ($exists -and -not $Overwrite) {
        Write-Host "Ignoré (existe) : $fileName" -ForegroundColor Yellow
        return
    }

    if (-not (Test-Path $destDir)) {
        New-Item -ItemType Directory -Path $destDir -Force | Out-Null
    }

    if ($Move) {
        Move-Item -LiteralPath $SourceFile -Destination $destFile -Force
    } else {
        Copy-Item -LiteralPath $SourceFile -Destination $destFile -Force
    }

    Write-Host "$action : $fileName" -ForegroundColor Green
}

function Invoke-MovieImportPlan {
    <#
    .SYNOPSIS
        Exécute un plan d'import de films en batch depuis un fichier CSV.

    .PARAMETER PlanPath
        Chemin vers le CSV (défaut : movie-import-plan.csv dans le même dossier).
        Colonnes attendues : SourceFile, MovieName, Year, Move

    .PARAMETER Overwrite
        Écrase les fichiers existants en destination.

    .EXAMPLE
        Invoke-MovieImportPlan
        Invoke-MovieImportPlan -PlanPath "C:\mon-plan-films.csv"
        Invoke-MovieImportPlan -Overwrite
    #>
    param(
        [string]$PlanPath = "$PSScriptRoot\movie-import-plan.csv",
        [switch]$Overwrite
    )

    if (-not (Test-Path $PlanPath)) {
        throw "Fichier de plan introuvable : $PlanPath"
    }

    $plan = Import-Csv -LiteralPath $PlanPath

    if (-not $plan) {
        Write-Warning "Le fichier CSV est vide."
        return
    }

    # Validation des lignes
    $errors = 0
    foreach ($row in $plan) {
        if (-not $row.SourceFile -or -not $row.MovieName -or -not $row.Year) {
            Write-Warning "Ligne invalide (colonnes manquantes) : $($row | Out-String)"
            $errors++
        } elseif (-not (Test-Path -LiteralPath $row.SourceFile)) {
            Write-Warning "Fichier source introuvable : $($row.SourceFile)"
            $errors++
        } elseif ($row.Year -notmatch '^\d{4}$') {
            Write-Warning "Année invalide pour '$($row.MovieName)' : '$($row.Year)' (format attendu : 4 chiffres)"
            $errors++
        }
    }

    if ($errors -gt 0) {
        Write-Host "`n$errors erreur(s) détectée(s). Corrigez le CSV avant de continuer." -ForegroundColor Red
        return
    }

    # Dry-run global
    Write-Host "=== DRY-RUN — aucune modification ===" -ForegroundColor Cyan
    foreach ($row in $plan) {
        $move = $row.Move -eq 'true'
        Import-MovieFile -SourceFile $row.SourceFile `
                         -MovieName  $row.MovieName `
                         -Year       ([int]$row.Year) `
                         -Move:$move `
                         -Overwrite:$Overwrite `
                         -WhatIf
    }

    Write-Host "`n=== Fin du dry-run — $($plan.Count) film(s) ===" -ForegroundColor Cyan
    $confirm = Read-Host "`nLancer l'import réel ? (o/N)"
    if ($confirm -notmatch '^[oO]$') {
        Write-Host "Import annulé." -ForegroundColor Yellow
        return
    }

    Write-Host "`n=== IMPORT EN COURS ===" -ForegroundColor Green
    foreach ($row in $plan) {
        $move = $row.Move -eq 'true'
        Import-MovieFile -SourceFile $row.SourceFile `
                         -MovieName  $row.MovieName `
                         -Year       ([int]$row.Year) `
                         -Move:$move `
                         -Overwrite:$Overwrite
    }
    Write-Host "`n=== Import batch terminé — $($plan.Count) film(s) traité(s) ===" -ForegroundColor Green
}
