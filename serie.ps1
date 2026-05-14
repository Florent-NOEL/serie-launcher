$ConfigPath = "$PSScriptRoot\config.json"

$Stopwords = @('the', 'of', 'a', 'an', 'and', 'or', 'le', 'la', 'les', 'de', 'des', 'du', 'un', 'une', 'et')

function Get-Config {
    if (-not (Test-Path $ConfigPath)) {
        throw "Fichier de configuration introuvable : $ConfigPath"
    }
    return Get-Content $ConfigPath -Raw | ConvertFrom-Json
}

function Get-Trigram {
    param([string]$SeriesName)

    # Retire l'année entre parenthèses ex: "Succession (2018)" -> "Succession"
    $name = $SeriesName -replace '\s*\(\d{4}\)\s*$', ''

    $words = $name -split '[\s\-_]+' |
    Where-Object { $_ -and $_ -notin $Stopwords } |
    ForEach-Object { $_.ToLower() }

    if (-not $words) { $words = @($name.ToLower()) }

    $trigram = ($words | ForEach-Object { $_[0] }) -join ''
    return $trigram.Substring(0, [Math]::Min(3, $trigram.Length))
}

function Invoke-Episode {
    param(
        [Parameter(Mandatory)][string]$Trigram,
        [Parameter(Mandatory)][int]   $Season,
        [Parameter(Mandatory)][int]   $Episode
    )

    $config = Get-Config
    $map = Get-SeriesMap

    $trigram = $Trigram.ToLower()
    if (-not $map.ContainsKey($trigram)) {
        Write-Error "Trigramme '$trigram' non reconnu. Utilisez Get-SeriesList pour voir les trigrammes disponibles."
        return
    }

    $seasonPad = $Season.ToString('00')
    $episodePad = $Episode.ToString('00')
    $pattern = "S${seasonPad}E${episodePad}"

    $file = $map[$trigram] | Where-Object { $_ -match [regex]::Escape($pattern) } | Select-Object -First 1

    if (-not $file) {
        Write-Error "Épisode introuvable — $($map[$trigram] | Split-Path -LeafBase | Select-Object -First 1 | ForEach-Object { ($_ -split ' - ')[0] }) $pattern"
        return
    }

    Write-Host "Lancement : $file"
    & $config.VideoPlayer $file
}

function Get-SeriesMap {
    $config = Get-Config
    $extensions = $config.VideoExtensions

    # Collecte tous les dossiers de séries depuis toutes les racines
    $seriesDirs = @()
    foreach ($root in $config.SeriesRoots) {
        if (-not (Test-Path $root)) { continue }
        Get-ChildItem -LiteralPath $root -Directory |
        ForEach-Object { $seriesDirs += $_ }
    }

    # Tri alphabétique pour stabilité des trigrammes
    $seriesDirs = $seriesDirs | Sort-Object Name

    # Génération des trigrammes avec résolution des conflits
    $trigramCount = @{}
    $trigramMap = @{}  # trigram -> SeriesDir

    foreach ($dir in $seriesDirs) {
        $base = Get-Trigram -SeriesName $dir.Name

        if (-not $trigramCount.ContainsKey($base)) {
            $trigramCount[$base] = 0
        }
        $trigramCount[$base]++

        $trigram = if ($trigramCount[$base] -eq 1) { $base } else { "$base$($trigramCount[$base])" }
        $trigramMap[$trigram] = $dir.FullName
    }

    # Construction de la map finale : trigram -> liste de chemins de fichiers vidéo
    $result = @{}

    foreach ($trigram in $trigramMap.Keys) {
        $seriesPath = $trigramMap[$trigram]

        $videos = Get-ChildItem -LiteralPath $seriesPath -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Extension -in $extensions } |
        Sort-Object FullName

        if ($videos) {
            $result[$trigram] = $videos.FullName
        }
    }

    return $result
}

function Show-SeriesList {
    param([string]$Filter = '')

    $map = Get-SeriesMap

    $rows = foreach ($trigram in ($map.Keys | Sort-Object)) {
        $files = $map[$trigram]
        $seasonCount = $files | ForEach-Object { Split-Path $_ -Parent } | Select-Object -Unique | Measure-Object | Select-Object -ExpandProperty Count
        $seriesName = Split-Path (Split-Path (Split-Path $files[0] -Parent) -Parent) -Leaf

        if ($Filter -and $seriesName -notlike "*$Filter*") { continue }

        [PSCustomObject]@{
            Trigramme = $trigram
            Saisons   = $seasonCount
            Série     = $seriesName
        }
    }

    $rows | Format-Table -AutoSize
}

function serie {
    param([string]$cmd)

    switch ($cmd) {
        'list' { Show-SeriesList }
        'ls' { Show-SeriesList }
        'search' { Show-SeriesList -Filter $args[0] }
        'f' { Show-SeriesList -Filter $args[0] }
        default {
            # $cmd = trigramme, $args = (s<saison>, <episode>)
            if ($args.Count -lt 2) {
                Write-Host "Usage : serie <trigramme> s<saison> <episode>"
                Write-Host "        serie list"
                return
            }
            if ($args[0] -match '^s(\d+)$') { $season = [int]$Matches[1] } else {
                Write-Error "Format saison invalide '$($args[0])' — attendu : s1, s2, ..."; return
            }
            Invoke-Episode -Trigram $cmd -Season $season -Episode ([int]$args[1])
        }
    }
}
