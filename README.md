# studio-scripts

Scripts de setup pour projets Studio — structure design, alias CLI.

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

Crée la structure `design/` à la racine du projet :

```
design/
├── maquettes/   — maquettes HTML Alexis (ignorées par git)
├── contexte/    — contexte sessions design
├── exports/     — exports finaux
└── contexte.md  — design system du projet (couleurs, typo, spacing…)
```

Ajoute aussi `design/maquettes/` au `.gitignore` du projet.

**Idempotent** — relancer le script sur un projet existant ne modifie rien.

## Installation de l'alias

Dans `~/.bashrc` :

```bash
alias studio-setup="bash ~/Studio/studio-scripts/setup-studio.sh"
```

Puis :

```bash
source ~/.bashrc
```
