# Serie Launcher

Launcher en ligne de commande PowerShell pour lancer des épisodes de séries TV via un trigramme court, et importer une bibliothèque vers une structure compatible Plex.

---

## Prérequis

- PowerShell 5.1+
- Un lecteur vidéo (mpv, VLC...)
- Copier `config.example.json` en `config.json` et adapter les chemins

---

## Configuration

```jsonc
{
  "SeriesRoots": ["D:\\Media\\Series"],   // un ou plusieurs dossiers racines
  "PlexTarget":  "D:\\Media\\Series",    // destination pour l'import de séries
  "MoviesTarget": "D:\\Media\\Movies",   // destination pour l'import de films
  "VideoExtensions": [".mkv", ".mp4", ".avi", ".m4v"],
  "VideoPlayer": "C:\\Program Files\\mpv\\mpv.exe"
}
```

---

## serie.ps1 — Lancement d'épisodes

### Syntaxe

```powershell
. .\serie.ps1

Invoke-Episode -Trigram <trigram> -Season <n> -Episode <n>
```

### Exemples

```powershell
Invoke-Episode -Trigram got  -Season 1 -Episode 1   # Game of Thrones S01E01
Invoke-Episode -Trigram bb   -Season 3 -Episode 5   # Breaking Bad S03E05
Invoke-Episode -Trigram bcs2 -Season 2 -Episode 1   # série en conflit, suffixe numérique
```

### Génération des trigrammes

Les trigrammes sont générés dynamiquement depuis les noms de dossiers :

| Dossier            | Trigramme |
|--------------------|-----------|
| Game of Thrones    | `got`     |
| Breaking Bad       | `bbd`     |
| Better Call Saul   | `bcs`     |
| House of Cards     | `hoc`     |
| The Boys           | `boy`     |

En cas de conflit, un suffixe numérique est ajouté (`bcs`, `bcs2`, `bcs3`...).

---

## import-series.ps1 — Import de séries

### Import d'un dossier

```powershell
. .\import-series.ps1

Import-SeriesFiles -SourcePath <chemin> -SeriesName <nom> [-Season <n>] [-Move] [-Overwrite] [-WhatIf]
```

| Paramètre     | Description                                          |
|---------------|------------------------------------------------------|
| `-SourcePath` | Dossier contenant les fichiers vidéo à importer      |
| `-SeriesName` | Nom exact Plex (ex : `"Game of Thrones"`, `"Succession (2018)"`) |
| `-Season`     | Numéro de saison (facultatif si détectable dans les noms de fichiers) |
| `-Move`       | Déplace les fichiers au lieu de les copier           |
| `-Overwrite`  | Écrase les fichiers déjà présents en destination     |
| `-WhatIf`     | Affiche le plan sans effectuer de modifications      |

**Exemples :**

```powershell
Import-SeriesFiles -SourcePath "D:\Downloads\GOT_S01" -SeriesName "Game of Thrones" -Season 1
Import-SeriesFiles -SourcePath "D:\Downloads\GOT_S01" -SeriesName "Game of Thrones" -Season 1 -Move
Import-SeriesFiles -SourcePath "D:\Downloads\GOT_S01" -SeriesName "Game of Thrones" -Season 1 -WhatIf
```

### Import en batch (CSV)

```powershell
Invoke-ImportPlan [-PlanPath <chemin_csv>] [-Overwrite]
```

| Paramètre    | Description                                                    |
|--------------|----------------------------------------------------------------|
| `-PlanPath`  | Chemin vers le CSV (défaut : `import-plan.csv` dans le dossier du script) |
| `-Overwrite` | Écrase les fichiers existants en destination                   |

Format du CSV (`import-plan.example.csv`) :

```csv
SourcePath,SeriesName,Season,Move
D:\Downloads\GOT_S01,Game of Thrones (2011),1,TRUE
D:\Downloads\Breaking.Bad.S01,Breaking Bad (2008),1,FALSE
```

Affiche un dry-run complet puis demande confirmation avant d'exécuter l'import.

---

## import-movies.ps1 — Import de films

### Import d'un film

```powershell
. .\import-movies.ps1

Import-MovieFile -SourceFile <chemin> -MovieName <nom> -Year <année> [-Move] [-Overwrite] [-WhatIf]
```

| Paramètre     | Description                                      |
|---------------|--------------------------------------------------|
| `-SourceFile` | Chemin complet vers le fichier vidéo source      |
| `-MovieName`  | Nom exact du film (ex : `"Inception"`)           |
| `-Year`       | Année de sortie (ex : `2010`)                    |
| `-Move`       | Déplace le fichier au lieu de le copier          |
| `-Overwrite`  | Écrase le fichier s'il existe déjà en destination|
| `-WhatIf`     | Affiche le plan sans effectuer de modifications  |

**Résultat :** `MoviesTarget\Inception (2010)\Inception (2010).mkv`

**Exemples :**

```powershell
Import-MovieFile -SourceFile "D:\Downloads\inception.mkv" -MovieName "Inception" -Year 2010
Import-MovieFile -SourceFile "D:\Downloads\inception.mkv" -MovieName "Inception" -Year 2010 -Move
Import-MovieFile -SourceFile "D:\Downloads\inception.mkv" -MovieName "Inception" -Year 2010 -WhatIf
```

### Import en batch (CSV)

```powershell
Invoke-MovieImportPlan [-PlanPath <chemin_csv>] [-Overwrite]
```

| Paramètre    | Description                                                          |
|--------------|----------------------------------------------------------------------|
| `-PlanPath`  | Chemin vers le CSV (défaut : `movie-import-plan.csv` dans le dossier du script) |
| `-Overwrite` | Écrase les fichiers existants en destination                         |

Format du CSV (`movie-import-plan.example.csv`) :

```csv
SourceFile,MovieName,Year,Move
D:\Downloads\Inception.2010.mkv,Inception,2010,TRUE
D:\Downloads\The.Dark.Knight.2008.mkv,The Dark Knight,2008,FALSE
```

Affiche un dry-run complet puis demande confirmation avant d'exécuter l'import.

---

## Structure Plex générée

```
SeriesRoot/
  Game of Thrones/
    Season 01/
      Game of Thrones - S01E01.mkv

MoviesTarget/
  Inception (2010)/
    Inception (2010).mkv
```
