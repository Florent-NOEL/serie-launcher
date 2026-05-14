# import-series.ps1 — Import et organisation de fichiers vidéo vers la bibliothèque Plex

$ConfigPath = "$PSScriptRoot\config.json"

function Get-ImportConfig {
    if (-not (Test-Path $ConfigPath)) {
        throw "Fichier de configuration introuvable : $ConfigPath"
    }
    return Get-Content $ConfigPath -Raw | ConvertFrom-Json
}

function Resolve-EpisodeInfo {
    param([string]$Filename)

    $base = [System.IO.Path]::GetFileNameWithoutExtension($Filename)

    # SxxExx / sXeX collés (ex: S01E02, s1e2)
    if ($base -match '(?i)S(\d{1,2})E(\d{1,3})') {
        return @{ Season = [int]$Matches[1]; Episode = [int]$Matches[2] }
    }

    # SxxExx avec séparateur tiret/underscore/point (ex: s1-e2, s01_e02, s1.e2)
    if ($base -match '(?i)S(\d{1,2})[-_.]E(\d{1,3})') {
        return @{ Season = [int]$Matches[1]; Episode = [int]$Matches[2] }
    }

    # 1x01 / 01x01
    if ($base -match '(\d{1,2})x(\d{2,3})') {
        return @{ Season = [int]$Matches[1]; Episode = [int]$Matches[2] }
    }

    # EP01 / E01 sans saison
    if ($base -match '(?i)(?:EP?)(\d{2,3})') {
        return @{ Season = $null; Episode = [int]$Matches[1] }
    }

    # Numéro isolé : "01", "episode 05", "- 12 -"
    if ($base -match '(?:^|\D)0*(\d{1,3})(?:\D|$)') {
        return @{ Season = $null; Episode = [int]$Matches[1] }
    }

    return $null
}

function Import-SeriesFiles {
    <#
    .SYNOPSIS
        Importe les fichiers vidéo d'un dossier source vers la bibliothèque Plex cible.

    .PARAMETER SourcePath
        Dossier contenant les fichiers vidéo à importer.

    .PARAMETER SeriesName
        Nom exact de la série au format Plex (ex : "Game of Thrones", "Succession (2018)").

    .PARAMETER Season
        Numéro de saison. Obligatoire si non détectable dans les noms de fichiers.

    .PARAMETER Move
        Déplace les fichiers au lieu de les copier.

    .PARAMETER WhatIf
        Affiche le plan sans effectuer de modifications.

    .EXAMPLE
        Import-SeriesFiles -SourcePath "C:\Downloads\GOT_S01" -SeriesName "Game of Thrones" -Season 1
        Import-SeriesFiles -SourcePath "C:\Downloads\GOT_S01" -SeriesName "Game of Thrones" -Move
        Import-SeriesFiles -SourcePath "C:\Downloads\GOT_S01" -SeriesName "Game of Thrones" -Season 1 -WhatIf
    #>
    param(
        [Parameter(Mandatory)][string]$SourcePath,
        [Parameter(Mandatory)][string]$SeriesName,
        [int]$Season = 0,
        [switch]$Move,
        [switch]$Overwrite,
        [switch]$WhatIf
    )

    $config = Get-ImportConfig

    if (-not $config.PlexTarget) {
        throw "PlexTarget non défini dans config.json. Ajoutez la clé 'PlexTarget' avec le chemin de votre bibliothèque Plex."
    }

    if (-not (Test-Path $SourcePath)) {
        throw "Dossier source introuvable : $SourcePath"
    }

    $extensions = if ($config.VideoExtensions) { $config.VideoExtensions } else { @('.mkv', '.mp4', '.avi', '.m4v') }

    $files = Get-ChildItem -LiteralPath $SourcePath -File |
             Where-Object { $_.Extension -in $extensions } |
             Sort-Object Name

    if (-not $files) {
        Write-Warning "Aucun fichier vidéo trouvé dans : $SourcePath"
        return
    }

    # Résolution saison/épisode + fallback séquentiel si aucun épisode détecté
    $parsed = foreach ($file in $files) {
        $info = Resolve-EpisodeInfo -Filename $file.Name
        [PSCustomObject]@{
            File    = $file
            Season  = if ($Season -gt 0) { $Season } elseif ($info -and $info.Season) { $info.Season } else { $null }
            Episode = if ($info) { $info.Episode } else { $null }
        }
    }

    # Fallback séquentiel : si aucun fichier n'a de numéro d'épisode détecté
    $allMissingEp = ($parsed | Where-Object { $null -eq $_.Episode }).Count -eq $parsed.Count
    if ($allMissingEp) {
        $seq = 1
        foreach ($item in $parsed) { $item.Episode = $seq++ }
        Write-Warning "Aucun numéro d'épisode détecté — numérotation séquentielle appliquée (1...$($parsed.Count))."
    }

    $seriesTarget = Join-Path $config.PlexTarget $SeriesName
    $action       = if ($Move) { "Déplacé" } else { "Copié" }
    $plan         = [System.Collections.Generic.List[PSCustomObject]]::new()

    foreach ($item in $parsed) {
        if ($null -eq $item.Season) {
            Write-Warning "Saison indéterminée pour '$($item.File.Name)' — utilisez -Season <n>. Fichier ignoré."
            continue
        }
        if ($null -eq $item.Episode) {
            Write-Warning "Numéro d'épisode indéterminable pour '$($item.File.Name)'. Fichier ignoré."
            continue
        }

        $sPad    = $item.Season.ToString('00')
        $ePad    = $item.Episode.ToString('00')
        $newName = "$SeriesName - S${sPad}E${ePad}$($item.File.Extension)"
        $destDir = Join-Path $seriesTarget "Season $sPad"
        $destFile = Join-Path $destDir $newName

        $plan.Add([PSCustomObject]@{
            Source      = $item.File.FullName
            Destination = $destFile
            Exists      = (Test-Path -LiteralPath $destFile)
        })
    }

    if ($plan.Count -eq 0) {
        Write-Warning "Aucun fichier à traiter."
        return
    }

    $conflicts = $plan | Where-Object { $_.Exists }

    Write-Host "`nPlan d'import pour '$SeriesName' :" -ForegroundColor Cyan
    foreach ($item in $plan) {
        $marker = if ($item.Exists) { " [EXISTE]" } else { "" }
        $color  = if ($item.Exists) { 'Yellow' } else { 'White' }
        Write-Host ("  {0,-45}  ->  {1}{2}" -f (Split-Path $item.Source -Leaf), $item.Destination, $marker) -ForegroundColor $color
    }

    if ($conflicts) {
        Write-Host "`n$($conflicts.Count) fichier(s) existent déjà en destination." -ForegroundColor Yellow
        if (-not $Overwrite) {
            Write-Host "Ils seront ignorés. Utilisez -Overwrite pour les écraser." -ForegroundColor Yellow
        } else {
            Write-Host "Ils seront écrasés (-Overwrite activé)." -ForegroundColor Yellow
        }
    }

    if ($WhatIf) {
        Write-Host "`n[WhatIf] Aucune modification effectuée." -ForegroundColor Yellow
        return
    }

    Write-Host ""
    $ok = 0; $skipped = 0
    foreach ($item in $plan) {
        if ($item.Exists -and -not $Overwrite) {
            Write-Host "Ignoré (existe) : $(Split-Path $item.Destination -Leaf)" -ForegroundColor Yellow
            $skipped++
            continue
        }

        $dir = Split-Path $item.Destination -Parent
        if (-not (Test-Path $dir)) {
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
        }

        if ($Move) {
            Move-Item -LiteralPath $item.Source -Destination $item.Destination -Force
        } else {
            Copy-Item -LiteralPath $item.Source -Destination $item.Destination -Force
        }

        Write-Host "$action : $(Split-Path $item.Destination -Leaf)" -ForegroundColor Green
        $ok++
    }

    $summary = "Import terminé : $ok fichier(s) $($action.ToLower())s"
    if ($skipped -gt 0) { $summary += ", $skipped ignoré(s) (déjà présents)" }
    Write-Host "`n$summary vers '$seriesTarget'." -ForegroundColor Cyan
}

function Invoke-ImportPlan {
    <#
    .SYNOPSIS
        Exécute un plan d'import en batch depuis un fichier CSV.

    .PARAMETER PlanPath
        Chemin vers le CSV (défaut : import-plan.csv dans le même dossier).
        Colonnes attendues : SourcePath, SeriesName, Season, Move

    .PARAMETER Overwrite
        Écrase les fichiers existants en destination.

    .EXAMPLE
        Invoke-ImportPlan                                      # dry-run puis confirmation
        Invoke-ImportPlan -PlanPath "C:\mon-plan.csv"
        Invoke-ImportPlan -Overwrite
    #>
    param(
        [string]$PlanPath = "$PSScriptRoot\import-plan.csv",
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
        if (-not $row.SourcePath -or -not $row.SeriesName -or -not $row.Season) {
            Write-Warning "Ligne invalide (colonnes manquantes) : $($row | Out-String)"
            $errors++
        } elseif (-not (Test-Path $row.SourcePath)) {
            Write-Warning "Dossier source introuvable : $($row.SourcePath)"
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
        Import-SeriesFiles -SourcePath $row.SourcePath `
                           -SeriesName $row.SeriesName `
                           -Season     ([int]$row.Season) `
                           -Move:$move `
                           -Overwrite:$Overwrite `
                           -WhatIf
    }

    Write-Host "`n=== Fin du dry-run ===" -ForegroundColor Cyan
    $confirm = Read-Host "`nLancer l'import réel ? (o/N)"
    if ($confirm -notmatch '^[oO]$') {
        Write-Host "Import annulé." -ForegroundColor Yellow
        return
    }

    Write-Host "`n=== IMPORT EN COURS ===" -ForegroundColor Green
    foreach ($row in $plan) {
        $move = $row.Move -eq 'true'
        Import-SeriesFiles -SourcePath $row.SourcePath `
                           -SeriesName $row.SeriesName `
                           -Season     ([int]$row.Season) `
                           -Move:$move `
                           -Overwrite:$Overwrite
    }
    Write-Host "`n=== Import batch terminé ===" -ForegroundColor Green
}
