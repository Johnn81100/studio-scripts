# Changelog

Les versions publiées de ce projet, et ce que chacune apporte.

Format basé sur [Keep a Changelog](https://keepachangelog.com/fr/1.1.0/),
versionnage selon [Semantic Versioning](https://semver.org/lang/fr/).

> Fichier engendré par `bash changelog.sh` depuis les messages de commit.
> Ne pas l'éditer à la main : la CI compare son contenu à l'historique.
>
> Seules les versions taguées y figurent. Le travail en cours se lit dans
> `git log` - l'y recopier obligerait à régénérer ce fichier à chaque
> commit, pour une information qui existe déjà.

## [3.2.0] - 2026-12-02

### Ajouté
- AGENTS.md publie la Release avec la section du CHANGELOG
- --no-design, et la relance signale un design/ retiré
- une rubrique Sécurité, alimentée par le type security

### Corrigé
- changelog.sh --verifier ignore les CRLF de la copie de travail
- plus de tiret cadratin dans docs/README.md généré
- la doc générée passe par Git Bash depuis PowerShell
- le contrôle ADR dit qu'il ne lit que les chemins du diff

### Modifié
- docs, test, ci et chore restent hors du CHANGELOG

## [3.1.0] - 2026-12-02

### Ajouté
- AGENTS.md dit de pousser main seule au premier push

### Corrigé
- le workflow généré passe à actions/checkout v7

## [3.0.0] - 2026-12-02

### Ajouté
- le CHANGELOG des projets générés s'engendre depuis les titres de PR

## [2.4.0] - 2026-11-24

### Ajouté
- la PR répond à « décision structurante », la CI exige l'ADR
- part-modeles.ps1, la part de chaque modele dans l'usage Claude Code

## [2.3.0] - 2026-09-22

### Ajouté
- le modèle AGENTS.md pose les conventions git du projet
- le projet généré explique son dossier de config Claude Code

### Corrigé
- la branche main sans exiger git 2.28
- le dépôt généré naît sur main, comme le supposent ses modèles

## [2.2.2] - 2026-08-31

### Corrigé
- dans un worktree, le nom du projet vient du dépôt, pas de la branche

## [2.2.1] - 2026-08-31

### Corrigé
- reconnaître un dépôt git dans un worktree

## [2.2.0] - 2026-08-31

### Ajouté
- nouvel-adr.sh, un ADR numéroté et indexé en une commande

## [2.1.0] - 2026-08-31

### Ajouté
- le refus suggère les flags lus sur le disque, et .graft/ s'en va
- --simuler, dit ce qui serait créé sans rien écrire

## [2.0.0] - 2026-08-31

### Ajouté
- --web/--mobile et --github/--gitlab obligatoires

## [1.2.0] - 2026-08-31

### Ajouté
- signaler un CLAUDE.md qui n'importe pas AGENTS.md
- sixième pilier Sobriété dans architecture.md

## [1.1.0] - 2026-08-28

### Ajouté
- AGENTS.md dans les projets générés, avec CLAUDE.md en pont

### Modifié
- le CHANGELOG ne liste plus que les versions taguées

## [1.0.0] - 2026-08-27

### Ajouté
- version 1.0.0 et CHANGELOG engendré depuis l'historique
- accumuler les checklists OWASP par section
- protéger le CHANGELOG sur GitHub et GitLab
- ignorer le cache d'index de Graft
- signaler que --mobile est sans objet avec --no-docs
- nommer la ligne et la commande fautives au rollback
- remplacer setup-studio.sh par init-project.sh
- ajout .gitattributes eol=lf dans le setup
- rollback atomique, nom projet auto, injection PROJECT_NAME
- init git, CLAUDE.md, .claude/ — structure Studio complète

### Corrigé
- rendre la suite de tests portable sur BSD
- commiter design/maquettes/ via un .gitkeep
- corriger le git add et mettre à jour le commentaire Usage
- rollback dirs en ordre inverse, git add ciblé, set -euo pipefail
- ajout .gitattributes dans le résumé final
- guard contre lancement depuis ~ ou /
- shebang env bash, guard sed sur .gitignore, tracking settings.json
- ordre rollback, tracking design/, détection OS pour sed -i
- idempotence contexte.md + .gitignore design/maquettes/

### Modifié
- sortir les modèles du script vers templates/
