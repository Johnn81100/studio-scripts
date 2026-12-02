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

## [3.1.0] - 2026-12-02

### Ajouté
- AGENTS.md dit de pousser main seule au premier push

### Corrigé
- le workflow généré passe à actions/checkout v7

### Interne
- actions/checkout v7 dans la CI du dépôt

## [3.0.0] - 2026-12-02

### Ajouté
- le CHANGELOG des projets générés s'engendre depuis les titres de PR

### Documentation
- passer un projet v2 au CHANGELOG engendré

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

### Documentation
- deux dérives du README, dont un chiffre sans gardien
- la règle d'entrée du scaffold, et son domaine de validité

## [2.2.2] - 2026-08-31

### Corrigé
- dans un worktree, le nom du projet vient du dépôt, pas de la branche

## [2.2.1] - 2026-08-31

### Corrigé
- reconnaître un dépôt git dans un worktree

### Documentation
- dire que la suite saute un test sous Git Bash

### Interne
- le README doit annoncer le nombre de cas réellement exécuté
- le test du symlink appelait le script sans ses flags

## [2.2.0] - 2026-08-31

### Ajouté
- nouvel-adr.sh, un ADR numéroté et indexé en une commande

## [2.1.0] - 2026-08-31

### Ajouté
- le refus suggère les flags lus sur le disque, et .graft/ s'en va
- --simuler, dit ce qui serait créé sans rien écrire

### Documentation
- le bump de VERSION prend son propre commit, en release:

## [2.0.0] - 2026-08-31

### Ajouté
- --web/--mobile et --github/--gitlab obligatoires

## [1.2.0] - 2026-08-31

### Ajouté
- signaler un CLAUDE.md qui n'importe pas AGENTS.md
- sixième pilier Sobriété dans architecture.md

### Interne
- VERSION 1.2.0

## [1.1.0] - 2026-08-28

### Ajouté
- AGENTS.md dans les projets générés, avec CLAUDE.md en pont

### Modifié
- le CHANGELOG ne liste plus que les versions taguées

### Interne
- assertions en if/then/else, désactivation SC2015 retirée
- linter exploitable sur les trois scripts
- refuser une VERSION qui diverge du tag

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

### Documentation
- aiguillage en tête et README rangé par lecteur
- expliquer les dossiers cachés dans le projet généré
- documenter --gitlab, la protection du CHANGELOG et OWASP par section
- retirer l'exemple --mobile --no-docs
- sections « Ce que le script ne fait pas » et « En cas d'échec »
- section Prérequis (bash, git, shellcheck)
- --no-docs retire aussi CHANGELOG.md, et mention du .gitkeep
- installer via un alias plutôt qu'un symlink
- update README with robustness fixes
- .gitattributes dans structure, note repo existant
- ajout guard HOME/racine
- rollback atomique et compatibilité cross-platform
- add README

### Interne
- valeur factice explicite dans le fixture .env
- actions/checkout v4 -> v5
- suite de tests sur ubuntu, macos et windows
- ajouter .gitattributes (eol=lf)
