# CLAUDE.md — Serie Launcher (PowerShell)

## Vue d'ensemble du projet

Launcher en ligne de commande PowerShell permettant de lancer des épisodes de séries TV via un identifiant court (trigramme), compatible avec une bibliothèque Plex.

---

## Objectifs

- Lancer un épisode rapidement : `serie got s1 1`
- Zéro fichier de config à maintenir manuellement
- Structure de fichiers 100% compatible Plex
- Résolution des trigrammes générée dynamiquement à partir des noms de dossiers

---

## Syntaxe de la commande

```
serie <trigramme> s<saison> <episode>
```

**Exemples :**

```powershell
serie got s1 1      # Game of Thrones S01E01
serie bb s3 5       # Breaking Bad S03E05
serie bcs2 s2 1     # Série en conflit, suffixe numérique
```

---

## Structure des fichiers (standard Plex)

```
$SeriesRoot/
  Game of Thrones/
    Season 01/
      Game of Thrones - S01E01.mkv
      Game of Thrones - S01E02.mkv
    Season 02/
      Game of Thrones - S02E01.mkv
  Breaking Bad/
    Season 01/
      Breaking Bad - S01E01.mkv
```

### Règles de nommage Plex

| Élément              | Format                                                |
| -------------------- | ----------------------------------------------------- |
| Dossier série        | Nom exact (avec year si besoin : `Succession (2018)`) |
| Dossier saison       | `Season XX` (zero-padded)                             |
| Fichier épisode      | `Nom Série - SXXEXX.ext`                              |
| Extensions acceptées | `.mkv`, `.mp4`, `.avi`                                |

---

## Génération des trigrammes

### Algorithme

1. Scanner `$SeriesRoot` pour lister les dossiers
2. Trier alphabétiquement (pour stabilité des trigrammes)
3. Pour chaque dossier :
   - Splitter le nom sur les espaces/tirets/underscores
   - Filtrer les **stopwords** (voir liste ci-dessous)
   - Prendre la 1ère lettre de chaque mot restant
   - Tronquer à 3 caractères (ou moins si le nom est court)
   - En cas de conflit : ajouter un suffixe numérique (`bcs`, `bcs2`, `bcs3`...)

### Stopwords ignorés

```
the, of, a, an, and, or
le, la, les, de, des, du, un, une, et
```

### Exemples de génération

| Dossier            | Mots filtrés       | Trigramme |
| ------------------ | ------------------ | --------- |
| `Game of Thrones`  | Game, Thrones      | `got`     |
| `Breaking Bad`     | Breaking, Bad      | `bbd`     |
| `Better Call Saul` | Better, Call, Saul | `bcs`     |
| `House of Cards`   | House, Cards       | `hoc`     |
| `The Boys`         | Boys               | `boy`     |
| `The Bear`         | Bear               | `bea`     |

> **Note :** Le tri alphabétique garantit que le même dossier obtient toujours le même trigramme, même après ajout de nouvelles séries.

---

## Architecture du script

```
serie.ps1
│
├── Get-SeriesMap       # Scanne le dossier et génère la map trigramme → path
├── Resolve-Episode     # Construit le chemin complet vers le fichier épisode
├── Invoke-Player       # Lance le lecteur vidéo avec le fichier résolu
└── Show-SeriesList     # Affiche la liste des séries et leurs trigrammes
```

---

## Variables de configuration

```powershell
$SeriesRoot = "D:\Media\Series"          # Racine de la bibliothèque
$VideoPlayer = "C:\Program Files\mpv\mpv.exe"  # Lecteur vidéo (mpv, vlc...)
$VideoExtensions = @('.mkv', '.mp4', '.avi', '.m4v')
```

---

## Comportement attendu

### Cas nominal

```
> serie got s1 1
→ Résolution : got = "Game of Thrones"
→ Fichier : D:\Media\Series\Game of Thrones\Season 01\Game of Thrones - S01E01.mkv
→ Lancement : mpv "D:\Media\...\Game of Thrones - S01E01.mkv"
```

### Trigramme introuvable

```
> serie xyz s1 1
→ Erreur : Trigramme 'xyz' non reconnu.
→ Astuce : utilisez `serie list` pour voir les trigrammes disponibles.
```

### Fichier épisode introuvable

```
> serie got s9 99
→ Erreur : Épisode introuvable — Game of Thrones S09E99
```

### Conflit de trigramme

```
→ "Better Call Saul" → bcs
→ "Black Clover Series" → bcs (conflit) → bcs2
```

---

## Commandes utilitaires

```powershell
serie list            # Liste toutes les séries avec leurs trigrammes
serie list got        # Détail d'une série (saisons et nb d'épisodes)
serie refresh         # Force le re-scan (utile après ajout de fichiers)
```

---

## Compatibilité Plex

- La structure générée est reconnue nativement par Plex Media Server
- Aucun symlink nécessaire : les deux systèmes pointent vers les mêmes fichiers
- Le scanner Plex doit pointer vers `$SeriesRoot`
- En cas de doute sur la reconnaissance, activer l'agent **TheTVDB** dans Plex

---

## Évolutions envisagées

- [ ] Fuzzy search sur le nom de série (`serie "game" s1 1`)
- [ ] Autocomplétion PowerShell (`Register-ArgumentCompleter`)
- [ ] Support des films (structure Plex différente)
- [ ] Reprise de lecture (mémoriser le dernier épisode lancé par série)
- [ ] Intégration Plex API pour marquer un épisode comme "vu"
