# studio-scripts

Scripts de démarrage de projet - structure design, documentation de cadrage, Claude Code, git.

## Usage

Dans un nouveau projet :

```bash
init-project                    # projet web (défaut)
init-project --mobile           # checklist OWASP Mobile Top 10
init-project --no-docs          # sans docs/ ni CHANGELOG.md (design pur, POC jetable)
init-project --mobile --no-docs # les deux
```

Sans installation :

```bash
bash ~/Studio/studio-scripts/init-project.sh
```

Une option inconnue est refusée avec la liste des options valides, sans rien créer.

## Ce que ça fait

Crée la structure à la racine du projet :

```
design/
├── maquettes/          - maquettes HTML Alexis (.gitkeep pour survivre au clone)
└── contexte.md         - design system du projet (couleurs, typo, spacing…)
docs/
├── README.md           - index : quel fichier ouvrir et quand
├── architecture.md     - les cinq piliers, à remplir au démarrage
├── security/owasp.md   - checklist OWASP, à remplir feature par feature
└── adr/
    ├── README.md       - index des décisions
    ├── 0000-template.md
    └── 0001-utiliser-les-adr.md
.claude/                - config, skills et agents Claude Code
brief/                  - documents fournis par le client (ignorés par git)
CHANGELOG.md            - historique des versions, format Keep a Changelog
.gitattributes          - fins de ligne LF
.gitignore
```

**Commité :** tout, sauf ce qui suit.

**Ignoré par git :** `brief/` (documents client) et `.claude/settings.local.json` (permissions personnelles, écrit automatiquement par Claude Code).

Les maquettes sont versionnées : produites par un LLM, elles ne sont pas reproductibles à l'identique - ce sont des sources, pas des artefacts.

### brief/ - les sources du client

Cahier des charges, spécifications, maquettes reçues, comptes rendus de cadrage. Ce sont des documents qui ne t'appartiennent pas : ils restent sur ta machine et n'entrent jamais dans un dépôt que le client ou un tiers pourrait cloner.

Ignoré par git ne veut pas dire invisible : Claude Code lit ces fichiers normalement, ce qui est tout l'intérêt du dossier.

Deux points de vigilance, rappelés dans le `brief/README.md` généré :

- pas d'identifiants ni de clés dedans, ils vont dans un gestionnaire de mots de passe
- le dossier n'étant pas versionné, il n'est pas sauvegardé - prévoir une copie ailleurs

### Le commit initial

Si le dossier n'a pas encore de repo git, le script en initialise un avec un commit initial.

**Il est ciblé** : seuls les fichiers créés par le script y entrent. Ce qui existait déjà dans le dossier - brouillons, `.env`, skills, code d'un autre outil - reste non suivi, et le script affiche combien d'éléments il a laissés de côté. À toi de faire le `git add` correspondant après avoir vérifié.

Si un `.gitignore` préexistant couvre un fichier que le script vient de créer, ce fichier est écarté du commit plutôt que forcé : ta règle prime.

### Pas de CLAUDE.md

Le script ne le génère plus. Au démarrage il n'aurait que des placeholders à écrire, et un fichier chargé à chaque session qui ne contient rien coûte du contexte sans changer de comportement. Lancer `/init` une fois la stack en place - le message de fin le rappelle.

Les règles de maintenance de la doc vivent dans `~/.claude/CLAUDE.md`, conditionnées à l'existence de chaque fichier.

### Les quatre outils de suivi

| Fichier | Déclencheur |
|---|---|
| `architecture.md` | Jour zéro, si possible avec le client. Relu en fin de phase. |
| `security/owasp.md` | À chaque feature touchant auth, données ou entrées non fiables. Reste vide au démarrage, c'est normal. |
| `adr/` | Au moment où on tranche une décision structurante. |
| `CHANGELOG.md` | À chaque PR, avant validation. À la racine, pas dans `docs/` - convention Keep a Changelog, GitHub/GitLab l'affichent automatiquement à cet emplacement. |

> ⚠️ Sur un repo existant, `.gitattributes` est créé sur le disque mais pas commité automatiquement. Normaliser les fins de ligne sur un repo existant est une décision d'équipe - faire `git add --renormalize .` manuellement quand tout le monde est synced.

## Ce que le script ne fait pas

- **Aucun remote, aucun push.** Le commit initial reste local. Créer le dépôt distant et le lier est une décision qui t'appartient.
- **Aucune stack.** Ni `npm init`, ni framework, ni gestionnaire de paquets : le script ne présume pas de la techno. Il pose la structure de cadrage, tu poses le code.
- **Aucun `CLAUDE.md`** - voir [Pas de CLAUDE.md](#pas-de-claudemd).
- **Aucun `git add` sur un dépôt existant.** Les fichiers sont créés sur le disque, l'index n'est pas touché : c'est à toi de relire puis d'ajouter.

## Garanties

**Idempotent** - relancer le script ne modifie aucun fichier existant. Les entrées `.gitignore` sont comparées en ligne entière et en littéral (`grep -qxF`), donc pas de doublon ni de faux positif sur une sous-chaîne.

**Atomique** - toute erreur déclenche un rollback : fichiers créés supprimés, dossiers retirés dans l'ordre inverse de création, entrées `.gitignore` restaurées, `.git/` supprimé s'il a été initialisé par le script. Un `design/` ou un `docs/` préexistant n'est jamais touché.

**Robuste** - `set -Eeuo pipefail`. Le `E` (errtrace) propage le trap `ERR` aux fonctions et sous-shells : sans lui, une erreur dans une fonction sortirait sans déclencher le rollback.

**Portable** - aucun appel à `sed`, donc aucune détection d'OS. Fonctionne tel quel sur macOS, Linux et Windows (Git Bash).

**Sécurisé** - refuse de s'exécuter depuis `~` ou `/`.

## En cas d'échec

Le script est transactionnel : il n'existe pas d'état intermédiaire. Soit tout est créé, soit rien ne l'est.

```
❌ Échec ligne 525 : grep -q "motif-absent" ./CHANGELOG.md
   rollback en cours...
   supprimé : ./design/contexte.md
   supprimé : ./design/maquettes/.gitkeep
↩️  Projet dans l'état initial.
```

La première ligne nomme la ligne et la commande fautives. Sans elle, une commande qui échoue sans rien écrire sur `stderr` - un `grep -q` qui ne trouve pas son motif, par exemple - ne laisserait aucune trace de sa cause, alors même que le rollback vient de tout effacer.

Ce qui suit liste ce qui a été défait, dans l'ordre. Le dossier revient à son état d'avant : rien à nettoyer à la main, tu peux corriger et relancer directement.

Ce qui existait avant le lancement n'est jamais touché - un `design/` ou un `docs/` préexistant, tes brouillons, ton `.gitignore`. Seul ce que le script a lui-même créé est retiré.

Le code de sortie est `1`, exploitable dans un script appelant.

## Prérequis

| Outil | Rôle | Sans lui |
|---|---|---|
| `bash` 3.2+ | Exécute le script | Rien ne tourne |
| `git` | Dépôt et commit initial | La structure est créée, l'init git est ignorée avec un message |
| `shellcheck` | Linter, étape 2 des vérifications | Le test correspondant est sauté, la suite reste verte |

`shellcheck` n'est utile que pour modifier le script, pas pour l'utiliser :

```bash
winget install koalaman.shellcheck   # Windows
brew install shellcheck              # macOS
```

## Installation

Dans `~/.bashrc` :

```bash
alias init-project="bash ~/Studio/studio-scripts/init-project.sh"
```

Puis :

```bash
source ~/.bashrc
```

L'alias pointe directement sur le dépôt : une modification du script est prise en compte immédiatement, il n'y a pas de copie à synchroniser.

Un alias n'existe que dans un shell bash interactif. Depuis un script, depuis PowerShell ou depuis un outil qui lance une commande non interactive, appeler le chemin complet :

```bash
bash ~/Studio/studio-scripts/init-project.sh
```

## Après avoir modifié le script

Dans cet ordre, depuis le dépôt :

```bash
cd ~/Studio/studio-scripts

# 1. Syntaxe - ne lance rien, vérifie seulement que le script est valide
bash -n init-project.sh

# 2. Linter - attrape les pièges bash classiques (quoting, tests, expansions)
shellcheck init-project.sh

# 3. Suite de tests - 76 cas, dans un dossier temporaire, sans effet sur tes projets
bash test-init-project.sh init-project.sh

# 4. Commit une fois les trois au vert
git add init-project.sh
git commit -m "..."
```

Si un outil manque, voir [Prérequis](#prérequis).

La suite de tests se termine par un décompte et sort en code 1 si un cas échoue - utilisable tel quel dans un hook ou une CI.

### Quand un test échoue

Un échec ne dit pas de quel côté est l'erreur : le script peut être en cause, le test aussi. Vérifier l'assertion avant de modifier le script.

### Après une modification du contenu généré

Les templates sont dans des heredocs. Certains tests vérifient leur contenu - nombre de piliers, lignes du tableau OWASP, absence de techno codée en dur. Ajouter un pilier ou une ligne OWASP demande de mettre à jour l'assertion correspondante dans `test-init-project.sh`.

## Tester une modification sans commiter

```bash
cd $(mktemp -d)
bash ~/Studio/studio-scripts/init-project.sh
tree -a -I '.git'
```
