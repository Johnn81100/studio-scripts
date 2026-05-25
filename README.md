# studio-scripts

Scripts de setup pour projets Studio — structure design, Claude Code, git.

## Usage

Dans un nouveau projet :

```bash
studio-setup
```

Ou sans alias :

```bash
bash ~/Studio/studio-scripts/setup-studio.sh
```

## Ce que ça fait

Crée la structure à la racine du projet :

```
design/
├── maquettes/   — maquettes HTML Alexis (ignorées par git)
├── exports/     — exports finaux (ignorés par git)
└── contexte.md  — design system du projet (couleurs, typo, spacing…)
CLAUDE.md        — instructions projet pour Claude Code
.claude/         — config Claude Code (ignorée par git)
.gitignore       — design/maquettes/, design/exports/, .claude/
```

**Commité dans le repo :** `.gitattributes`, `.gitignore`, `design/contexte.md`, `CLAUDE.md`

**Ignoré par git :** `design/maquettes/`, `design/exports/`, `.claude/`

Si le dossier n'a pas encore de repo git, le script en initialise un avec un commit initial.

> ⚠️ Sur un repo existant, `.gitattributes` est créé sur le disque mais pas commité automatiquement. Normaliser les fins de ligne sur un repo existant est une décision d'équipe — faire `git add --renormalize .` manuellement quand tout le monde est synced.

**Idempotent** — relancer le script sur un projet existant ne modifie rien.

**Atomique** — si une erreur survient, le script rollback automatiquement : fichiers créés supprimés (dans l'ordre inverse de création), entrées `.gitignore` retirées, `.git/` supprimé si initialisé par le script.

**Robuste** — `set -euo pipefail` : arrêt immédiat sur toute erreur, variable non définie ou échec dans un pipe. Seuls les fichiers effectivement créés par le script sont commités (`git add` ciblé via `CREATED_FILES`).

**Compatible macOS / Linux / Windows (Git Bash)** — détection automatique de l'OS pour `sed`.

**Sécurisé** — refuse de s'exécuter depuis `~` ou `/` pour éviter de polluer le dossier utilisateur.

## Installation de l'alias

Dans `~/.bashrc` :

```bash
alias studio-setup="bash ~/Studio/studio-scripts/setup-studio.sh"
```

Puis :

```bash
source ~/.bashrc
```
