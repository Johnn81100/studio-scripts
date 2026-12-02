# studio-scripts

[![tests](https://github.com/Johnn81100/studio-scripts/actions/workflows/tests.yml/badge.svg)](https://github.com/Johnn81100/studio-scripts/actions/workflows/tests.yml)

Scripts de démarrage de projet - structure design, documentation de cadrage, Claude Code, git.

**Tu veux t'en servir** → [Prérequis](#prérequis) · [Installation](#installation) · [Usage](#usage)

**Tu veux le modifier** → [Les modèles](#les-modèles) · [Après avoir modifié le script](#après-avoir-modifié-le-script)

**Tu veux comprendre un choix** → [Garanties](#garanties) · [Ce qu'il ne fait pas](#ce-que-le-script-ne-fait-pas) · [En cas d'échec](#en-cas-déchec)

## Prérequis

| Outil | Rôle | Sans lui |
|---|---|---|
| `bash` 3.2+ | Exécute le script | Rien ne tourne |
| `git` | Dépôt et commit initial, sur `main` quelle que soit ta config | La structure est créée, l'init git est ignorée avec un message |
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

Un alias n'existe que dans un shell bash interactif. Depuis un script ou depuis un outil qui lance une commande non interactive, appeler le chemin complet :

```bash
bash ~/Studio/studio-scripts/init-project.sh
```

Depuis PowerShell, pas `bash` seul : sous Windows, il lance WSL, qui ne lit pas un dépôt ou un worktree Windows (`changelog.sh --verifier` y annonce à tort un CHANGELOG périmé). Appeler Git Bash par son chemin :

```powershell
& "$env:ProgramFiles\Git\bin\bash.exe" ~/Studio/studio-scripts/init-project.sh --web --github
```

Un lien symbolique fonctionne aussi, si tu préfères `~/bin` au `.bashrc` :

```bash
ln -s ~/Studio/studio-scripts/init-project.sh ~/bin/init-project
```

Le script suit les liens jusqu'à sa vraie position avant de chercher ses modèles, et reste disponible hors shell interactif.

## Usage

Dans un nouveau projet — **le référentiel OWASP et la forge sont obligatoires** :

```bash
init-project --web --github             # le cas courant
init-project --mobile --gitlab          # appli mobile sur GitLab
init-project --web --mobile --github    # monorepo : les deux surfaces d'attaque
init-project --no-docs                  # design pur, POC jetable : aucun des deux
init-project --web --github --no-design # projet sans interface : pas de design/
init-project --web --github --simuler   # dit ce qu'il ferait, n'écrit rien
```

Aucune option n'a de valeur par défaut, et c'est délibéré. Un défaut décidait à ta
place d'un choix qui laisse des fichiers commités dans le projet : `init-project`
lancé dans un dépôt GitLab y créait un `.github/`, en silence et en vert. La
commande voulait dire deux choses selon le dossier où on la tapait.

Ce script se lance une dizaine de fois par an. À cette fréquence on ne se souvient
plus des options — le refus les liste, et il est la seule documentation qu'on lise
au bon moment :

```
⚠️  Il manque un choix, et le script ne le fait pas à ta place.

   Référentiel OWASP   --web      le Top 10 web
                       --mobile   le Mobile Top 10
                       les deux   un monorepo qui porte les deux surfaces

   Forge               --github   template de PR + job Actions
                       --gitlab   template de MR + job GitLab CI
```

`--no-docs` échappe à la règle : sans `docs/` il n'y a ni checklist ni CHANGELOG,
donc aucun des deux choix ne s'applique. La règle générale, valable pour les
options futures — **obligatoire quand les branches sont équivalentes, défaut quand
l'une est la raison d'être de l'outil.**

`--no-design` suit la même règle : `design/` sert à l'agent de design, c'est un
défaut, et l'option le retire pour un projet sans interface (un bot, une API).
Elle retire aussi la case `design/contexte.md` des templates de PR et de MR.
Comme toute option, elle se redonne à chaque relance : sans elle, la relance
recrée `design/`. Le script le signale avant, quand le projet est déjà
échafaudé et n'a plus de `design/` :

```
⚠️  design/ est absent d'un projet déjà échafaudé : la relance va le recréer.
    S'il a été retiré exprès, arrête ici et relance avec --no-design.
```

`brief/` n'a pas d'option : ignoré par git, il ne recrée qu'un pense-bête
local, sans rien dans un commit.

Les référentiels **s'accumulent**, en un lancement ou en deux : `--web` puis
`--mobile` donne les deux dans un seul `docs/security/owasp.md`, dans n'importe
quel ordre et sans doublon. Les forges aussi. Voir
[OWASP : une section par référentiel](#owasp--une-section-par-référentiel).

Sans installation :

```bash
bash ~/Studio/studio-scripts/init-project.sh --web --github
```

Une option inconnue est refusée avec la liste des options valides, sans rien créer.

### Écrire un ADR : `nouvel-adr.sh`

```bash
bash docs/adr/nouvel-adr.sh "Utiliser Postgres plutôt que Mongo"
```

```
✅ docs/adr/0002-utiliser-postgres-plutot-que-mongo.md - créé (Proposé)
   docs/adr/README.md - ligne ajoutée au tableau

💡 Reste à remplir : Contexte, Décision, Alternatives écartées, Conséquences.
```

`AGENTS.md` portait le déclencheur, `0000-template.md` le format — entre les deux
il restait cinq gestes : trouver le numéro suivant, copier le modèle, fabriquer
le nom de fichier, remplacer titre, date et statut, ajouter la ligne d'index.
C'est là que les ADR meurent. Pas par désaccord sur leur utilité : par cinq
gestes de trop, au moment précis où on veut retourner coder.

Le helper fait le mécanique et **rien d'autre**. Les quatre sections restent
vides — un ADR pré-rempli serait exactement ce que l'interdit d'`AGENTS.md`
proscrit, un arbitrage qui n'a pas eu lieu.

| Il fait | Il ne fait pas |
|---|---|
| numéro suivant, sur quatre chiffres | le contenu |
| nom de fichier depuis le titre | `git add` |
| titre, date du jour, statut `Proposé` | ouvrir un éditeur |
| la ligne du tableau de `README.md` | passer un ADR à `Accepté` |

Le passage de `Proposé` à `Accepté` se fait à la main, dans le fichier et dans
l'index. C'est un arbitrage, pas un geste mécanique, et un `--accepter`
donnerait l'illusion que valider une décision est une commande.

**Il refuse** plutôt que d'écraser : sans titre, sans `0000-template.md` à côté
de lui, si un ADR porte déjà ce titre, ou si le titre ne donne aucun nom de
fichier utilisable. Et il est transactionnel — si la ligne d'index ne peut pas
être écrite, le fichier créé est retiré. Un ADR absent de l'index est pire qu'un
ADR non créé : il ne se voit pas.

Le titre garde ses accents dans l'index, le nom de fichier non :
`"Élève & Cie : l'API REST"` donne `0003-eleve-cie-l-api-rest.md`.

> **Numérotation séquentielle, et sa limite.** Deux personnes qui créent un ADR
> chacune sur sa branche obtiennent toutes les deux `0002`. Git signalera le
> conflit sur `README.md`, mais pas sur les deux fichiers, qui portent des noms
> différents. L'alternative serait un horodatage en guise de numéro, illisible
> dans un index. C'est documenté, pas corrigé.

**Il ne se déclenche jamais seul.** Ni hook, ni job CI : aucun diff ne permet de
détecter qu'une décision structurante vient d'être prise, et c'est bien pourquoi
c'est un déclencheur écrit en français plutôt qu'un contrôle automatique. Il est
appelé par toi, ou par l'agent qui lit le tableau d'`AGENTS.md` — lequel nomme
désormais la commande. Sans ça l'outil existerait et personne ne le connaîtrait,
le même piège que l'`AGENTS.md` créé sans son pont dans `CLAUDE.md`.

### Le refus se souvient à ta place

Sur un projet **neuf**, le refus déroule le catalogue : tu choisis, il faut voir
les options. Sur un projet **déjà échafaudé**, tu ne choisis pas — tu te
souviens. Le disque porte la réponse, le refus la lit :

```
⚠️  Il manque un choix, et le script ne le fait pas à ta place.

   Ce projet porte déjà :
      docs/security/owasp.md, section Web      → --web
      docs/security/owasp.md, section Mobile   → --mobile
      .gitlab-ci.yml                           → --gitlab

   La commande qui l'a créé était donc :
      init-project --web --mobile --gitlab

   Ajoute --simuler pour voir ce qu'une relance changerait.
```

Le catalogue **laisse la place** au rappel au lieu de s'empiler dessus — un
message de quinze lignes qui en gagne six n'est plus lu par personne.

Le script ne décide toujours rien : la commande se retape à la main. C'est ce
geste qui fait qu'on la regarde, là où un défaut appliqué en silence ne se
découvre que six mois plus tard.

**Si un seul axe est lisible** — une forge trouvée mais pas de checklist OWASP —
le bloc « porte déjà » montre ce qui a été trouvé, et le catalogue ne subsiste
que pour l'axe inconnu. Aucune commande n'est suggérée dans ce cas : incomplète,
elle serait refusée à son tour, ce qui serait une façon coûteuse de ne rien dire.

Les signaux sont les mêmes que ceux de l'avertissement de contradiction, et
vivent au même endroit dans le script — quatre fonctions, une seule source. Deux
copies de cette liste divergeraient un jour.

| Signal | Conclusion |
|---|---|
| `.gitlab-ci.yml`, `.gitlab/merge_request_templates/Default.md` | `--gitlab` |
| `.github/workflows/changelog.yml`, `.github/pull_request_template.md` | `--github` |
| ligne `\| A01 ` dans `docs/security/owasp.md` | `--web` |
| ligne `\| M1 ` dans `docs/security/owasp.md` | `--mobile` |
| aucun `design/`, dans un projet reconnu par l'une des lignes précédentes | `--no-design` |

Jamais le dossier `.github/` : il existe dans quantité de dépôts pour
`dependabot.yml` ou `CODEOWNERS`, et le prendre pour un signal ferait crier au
faux positif sur un projet GitLab parfaitement sain.
### `--simuler` — voir avant d'écrire

```bash
init-project --web --mobile --gitlab --simuler
```

```
🔍 Simulation - Capstone : rien ne sera écrit.
   ./design/contexte.md - déjà présent, conservé
   ./docs/security/owasp.md - checklist web déjà présente, conservée
   ./docs/security/owasp.md - checklist mobile serait ajoutée
   ./docs/adr/0000-template.md - serait créé
   …
🔍 Simulation terminée - aucun fichier écrit, aucun dossier créé.
   Relance sans --simuler pour appliquer.
```

Le script est additif : relancé dans un projet vivant, il crée ce qui manque et
ne touche à rien d'autre. `--simuler` est ce qui permet de le vérifier **avant**,
sur ce projet-là, plutôt que de faire confiance à cette phrase.

Les messages sont ceux du lancement réel, au temps du verbe près — « serait créé »
au lieu de « créé ». Un test compare les deux listes pour qu'elles ne puissent pas
diverger : une simulation qui décrit un autre lancement que celui qu'on va faire
ne servirait à rien.

Le contrat d'options vaut aussi ici : `--simuler` simule une commande précise,
donc `--web`/`--mobile` et `--github`/`--gitlab` restent obligatoires.

> **Ce qui garantit qu'elle n'écrit pas.** Le script a onze points d'écriture, et
> lire le code ne prouve rien — il suffit d'en oublier un, aujourd'hui ou dans une
> version future. La garantie est un test : il prend l'empreinte d'un projet à
> moitié construit, lance la simulation, et compare. Un octet de différence et la
> suite échoue.

### Mesurer la part de chaque modèle : `part-modeles.ps1`

Script PowerShell, indépendant de `init-project.sh`. Il lit l'usage de Claude
Code via `ccusage` et répartit tokens et coût par modèle.

```powershell
powershell -ExecutionPolicy Bypass -File part-modeles.ps1 -Depuis 20260929
```

```text
Usage Claude Code depuis 20260929

Modele Tokens      Part Cout ($) PrixManquant
------ ------      ---- -------- ------------
opus   134 587 130 98 %    78,86        False
sonnet 3 062 807   2 %      1,99        False
```

`-Depuis` attend une date au format `AAAAMMJJ`. La colonne `PrixManquant`
signale qu'un modèle n'avait pas de tarif connu : le coût affiché est alors
incomplet.

Il répond à une question simple : où part réellement le budget. La délégation
à des sous-agents `sonnet` ne déplace presque rien tant que la session
principale, elle, tourne sur Opus.

## Ce que ça fait

Crée la structure à la racine du projet :

```
design/
├── maquettes/          - maquettes HTML Alexis (.gitkeep pour survivre au clone)
└── contexte.md         - design system du projet (couleurs, typo, spacing…)
docs/
├── README.md           - index : quel fichier ouvrir et quand
├── architecture.md     - les six piliers, à remplir au démarrage
├── security/owasp.md   - checklist OWASP, à remplir feature par feature
└── adr/
    ├── README.md       - index des décisions
    ├── 0000-template.md
    ├── nouvel-adr.sh    - crée un ADR numéroté et l'inscrit dans l'index
    └── 0001-utiliser-les-adr.md
.ci/
├── check-adr.sh        - vérifie qu'une décision structurante déclarée a son ADR
└── adr-signaux.txt     - signaux propres à la stack, livré sans ligne active
.github/                - avec --github ; --gitlab donne .gitlab/ + .gitlab-ci.yml
├── pull_request_template.md
└── workflows/changelog.yml
.claude/                - config, skills et agents Claude Code
brief/                  - documents fournis par le client (ignorés par git)
AGENTS.md               - règles de maintenance et conventions git, lues par les agents
CLAUDE.md               - une ligne : @AGENTS.md (Claude Code ne lit pas AGENTS.md)
CHANGELOG.md            - versions taguées, engendré depuis les titres de PR
changelog.sh            - l'engendre, et contrôle titres de PR et commits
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

### AGENTS.md, et CLAUDE.md comme pont

Un projet cloné arrivait avec des fichiers de suivi vides et **aucune indication de quand les remplir** : la règle restait sur la machine de celui qui avait créé le projet. `AGENTS.md` la fait voyager avec le dépôt.

Il contient cinq choses, et rien d'autre :

- **un amorçage**, une seule fois : si `brief/` contient des documents et qu'`architecture.md` est encore au modèle, proposer un premier jet. Proposer, pas décider.
- **des déclencheurs** : une décision tranchée → un ADR ; une feature touchant l'authentification → la ligne OWASP ; une dépendance ajoutée → relire `architecture.md`.
- **des interdits** : ne jamais cocher une ligne OWASP sans pointer un fichier réel, ne jamais rédiger un ADR pour une décision non prise.
- **des conventions git** : branche d'intégration, nommage des branches, emplacement des worktrees, fusion en squash (voir [Les conventions git](#les-conventions-git)).
- **une procédure de release** : qui propose le palier, qui pose le tag, quand régénérer le CHANGELOG (voir [La protection du CHANGELOG](#la-protection-du-changelog)).

Les interdits ne sont pas décoratifs. Sans eux, un agent à qui on demande de « remplir la documentation » produit dix lignes OWASP plausibles et invérifiables — un fichier faussement rassurant, pire que le vide parce que le vide, lui, se voit.

> **Des déclencheurs, pas des tâches.** Une tâche se fait une fois ou jamais ; un déclencheur se rappelle au bon moment, indéfiniment.

**Pourquoi deux fichiers.** `AGENTS.md` est la convention neutre, lue par plusieurs agents. Claude Code, lui, [lit `CLAUDE.md` et non `AGENTS.md`](https://code.claude.com/docs/en/memory) : le `CLAUDE.md` généré n'est donc qu'une ligne, `@AGENTS.md`, qui importe le premier. Les instructions propres à Claude Code se placent sous cet import.

Un lien symbolique ferait la même chose, mais exige les droits administrateur ou le mode développeur sous Windows — écarté pour un outil censé fonctionner partout.

**Si un `CLAUDE.md` existe déjà** — le cas normal sur un projet en cours — il est conservé tel quel, et le pont n'est pas ajouté : un import glissé dans ton fichier changerait ce que l'agent lit sans que tu l'aies demandé. `AGENTS.md` serait alors créé mais lu par personne, ce que rien ne signalait. Le script le dit maintenant en fin de sortie :

```
⚠️  ./CLAUDE.md ne contient pas @AGENTS.md : les règles de maintenance
   d'AGENTS.md ne seront lues par aucun agent. Ajouter l'import en tête
   de ton CLAUDE.md - le script ne modifie pas un fichier que tu as
   écrit, même pour une seule ligne.
```

La détection cherche la chaîne `@AGENTS.md` n'importe où dans le fichier, pas une ligne exacte : l'import peut être indenté ou suivi d'un commentaire, seule sa présence compte.

> Le `CLAUDE.md` généré avait été retiré parce qu'il n'aurait contenu que des placeholders. L'objection ne tient plus : il ne contient aucun contenu, il pointe. Et `AGENTS.md` porte des règles utiles dès la première seconde.

### Les conventions git

Une session qui s'interdit de supposer une convention de branche bloque au premier commit : elle ne sait ni comment nommer la branche, ni où travailler, ni quelle branche ne pas toucher, et attend un arbitrage que personne n'a écrit. Le scaffold tranche donc, plutôt que de laisser le silence trancher à chaque projet.

| Quoi | Défaut | Ce qu'il débloque |
|---|---|---|
| Branche d'intégration | `main`, jamais de développement dessus | La branche à ne pas toucher, et la base des autres |
| Nom de branche | `type/description`, en français, minuscules, tirets | Nommer sans demander |
| Types | `feat`, `fix`, `docs`, `refactor`, `test`, `chore` | Les six préfixes de commit les plus courants : un seul vocabulaire à retenir |
| Préfixes de commit | Les six, plus `perf`, `ci`, `security` et `release` | La table de `changelog.sh` : `feat`, `fix`, `refactor`, `perf` et `security` entrent au CHANGELOG, les autres restent dans `git log`. Un type inconnu est refusé par la CI |
| Fusion | Squash uniquement, le titre de PR devient le commit | Une PR, une ligne de CHANGELOG, rédigée avant la fusion |
| Premier push | `main` seule, avant toute autre branche | La branche par défaut du dépôt distant, sans la corriger après coup |
| Avec une issue | Le numéro après le type : `feat/12-carte-pays` | Le lien branche/issue sans casser le tri par type |
| Où travailler | Un worktree par branche, dans `.claude/worktrees/` | Deux sessions en parallèle sans se déplacer le sol |

Ce sont des défauts, pas des contraintes : ils vivent dans l'`AGENTS.md` du projet, qui est un fichier du projet. Une équipe qui livre depuis `develop`, ou qui nomme ses branches en anglais, change la ligne concernée et le reste tient.

**Ce qui n'y est pas : le dépôt distant.** Où il vit, à quel nom il est créé, à partir de quand : ce sont des questions de contexte, pas des conventions de branche. Un projet en prestation, un projet perso et un fork interne y répondent différemment, et aucune valeur par défaut ne serait vraie plus d'une fois sur deux. Une telle règle s'ajoute à la main dans l'`AGENTS.md` du projet qui en a besoin.

Une exception : le premier push. Pousser `main` seule d'abord est vrai pour tout projet, quel que soit le dépôt distant, et l'oublier fait d'une autre branche la branche par défaut : les outils de revue ne relisent plus les PR vers `main`, et un clone ressort la mauvaise branche.

> **La règle d'entrée du scaffold porte sur les fichiers**, pas sur les sections : celle-ci n'ajoute rien à maintenir, elle remplit un fichier qui existe déjà. Le filtre qu'elle doit passer est celui d'`AGENTS.md` : une règle qui, sans le dépôt, resterait sur la machine de celui qui a créé le projet.

### Les quatre outils de suivi

| Fichier | Déclencheur |
|---|---|
| `architecture.md` | Jour zéro, si possible avec le client. Relu en fin de phase. |
| `security/owasp.md` | À chaque feature touchant auth, données ou entrées non fiables. Reste vide au démarrage, c'est normal. Un référentiel par section : web, mobile, ou les deux. |
| `adr/` | Au moment où on tranche une décision structurante. |
| `CHANGELOG.md` | Jamais à la main : engendré à chaque version taguée. À chaque PR, c'est le titre qui s'écrit, et il devient la ligne. À la racine, pas dans `docs/` : convention Keep a Changelog, GitHub/GitLab l'affichent automatiquement à cet emplacement. |

> ⚠️ Sur un repo existant, `.gitattributes` est créé sur le disque mais pas commité automatiquement. Normaliser les fins de ligne sur un repo existant est une décision d'équipe - faire `git add --renormalize .` manuellement quand tout le monde est synced.

### La protection du CHANGELOG

Depuis la v3, le CHANGELOG d'un projet généré n'est plus écrit à la main : `changelog.sh`, copié à la racine, le reconstruit depuis les commits de `main`, comme dans ce dépôt (voir [Le CHANGELOG s'engendre](#le-changelog-sengendre)). Il reste un livrable relu par un humain, jury ou client : ce qui s'écrit pour lui, c'est **le titre de chaque PR**, qui devient sa ligne.

Cela tient à deux conditions, que la CI contrôle :

| Condition | Pourquoi | Contrôle |
|---|---|---|
| Fusion en squash, message = titre de PR | Une PR donne une ligne. En merge commits, chaque commit de branche en donnerait une, `wip` compris | Réglage de la forge, à faire une fois |
| Titre au format `type: sujet`, type connu | `changelog.sh` ignore en silence un type absent de sa table : la PR disparaîtrait du CHANGELOG | `changelog.sh --titre`, à chaque PR/MR |
| Le fichier commité correspond à l'historique | Une édition à la main, ou un tag sans régénération | `changelog.sh --verifier`, à chaque PR/MR |
| Les commits arrivés sur `main` ont un type connu | Un titre retouché dans la boîte de squash, ou une poussée directe | `changelog.sh --plage`, à chaque push sur `main` (filet : il signale, il ne bloque pas) |

Le contrôle des types lit la même table que la génération : deux listes finiraient par diverger. N'entrent au CHANGELOG que les types qui changent quelque chose pour qui utilise le projet, comme les rubriques de Keep a Changelog : `feat` (Ajouté), `fix` (Corrigé), `refactor` et `perf` (Modifié), `security` (Sécurité), pour qu'une faille corrigée ne se noie pas dans les corrections. `docs`, `test`, `ci`, `chore`, `release` et `init` sont reconnus mais tenus hors du fichier. Les deux derniers servent aux bumps de version et au commit initial du scaffold. Une PR de migration d'outillage ne change rien pour l'utilisateur du projet : elle s'intitule `chore:` et ne s'inscrit pas. Les commits d'une branche ne sont pas contrôlés : en squash, ils n'atteignent pas `main`.

Le cas qui a motivé le contrôle du titre est réel : la PR #7 de ce dépôt s'intitulait « Ajouter part-modeles.ps1 : … », sans préfixe. Fusionnée en squash sur son titre, elle aurait disparu de la v2.4.0 sans que rien ne le signale.

| | GitHub (`--github`) | GitLab (`--gitlab`) |
|---|---|---|
| Template | `.github/pull_request_template.md` | `.gitlab/merge_request_templates/Default.md` |
| Job CI | `.github/workflows/changelog.yml` | `.gitlab-ci.yml` |
| Titre | `github.event.pull_request.title`, passé par `env` | `$CI_MERGE_REQUEST_TITLE` |
| Plage poussée | `github.event.before` .. `github.sha` | `$CI_COMMIT_BEFORE_SHA` .. `$CI_COMMIT_SHA` |
| Base du diff (ADR) | `origin/$BASE_REF` | `$CI_MERGE_REQUEST_DIFF_BASE_SHA` |
| Historique complet | `fetch-depth: 0` | `GIT_DEPTH: 0` |
| Réglage de fusion | Settings › General › Pull Requests : squash seul, *Default commit message* = *Pull request title* | Settings › Merge requests : *Squash commits when merging* = *Require*, modèle de message `%{title}` |

> ⚠️ **Le défaut de GitHub est un piège.** Avec *Default message*, une PR d'un seul commit prend le message de ce commit, pas le titre. C'est le réglage de ce dépôt (`COMMIT_OR_PR_TITLE`). Le titre contrôlé par la CI ne serait alors pas celui qui arrive sur `main`.

`check-adr.sh` ramène les deux bases au même point avec `git merge-base` : GitHub fournit la pointe de la branche cible, qui a pu avancer depuis, GitLab fournit déjà la base de fusion.

GitHub ajoute ` (#12)` au titre en squashant : la ligne du CHANGELOG garde le numéro de la PR. Le titre passe par une variable d'environnement, jamais par une interpolation `${{ }}` dans la commande : il est écrit par l'auteur de la PR. GitLab ne relance pas le pipeline quand le titre change, il faut relancer le job.

Les mêmes contrôles se lancent en local :

```bash
bash changelog.sh --titre "feat: export CSV des commandes"
bash changelog.sh --verifier
```

Sous Windows, dans Git Bash, ou depuis PowerShell par `& "$env:ProgramFiles\Git\bin\bash.exe" changelog.sh --verifier` (voir [Installation](#installation)). Le `docs/README.md` généré le dit aussi.

Il n'y a plus d'échappatoire `skip-changelog` : toute PR a un type, et une PR de coquille s'intitule `docs:` ou `chore:`, deux types qui restent hors du CHANGELOG.

#### Publier une version, dans un projet généré

La procédure est écrite dans l'`AGENTS.md` du projet. Elle sépare ce qui revient à l'agent (proposer) de ce qui revient à l'humain (taguer) :

1. L'agent propose le palier d'après les types depuis le dernier tag : `!` donne une majeure, `feat` une mineure, sinon un correctif.
2. Si le projet porte son numéro dans un fichier (`package.json`, `pubspec.yaml`…), une PR `release: x.y.z` le monte. Sinon, rien.
3. L'humain pose `git tag -a vx.y.z` sur le commit de `main` et le pousse.
4. Une PR `docs: CHANGELOG vx.y.z` contient la sortie de `bash changelog.sh`.
5. Une fois cette PR fusionnée, l'humain publie la Release de la forge, avec pour notes la section du CHANGELOG que l'agent a préparée : `gh release create vx.y.z --verify-tag --title vx.y.z --notes-file <notes>` sur GitHub, Deploy › Releases sur GitLab.

La Release est l'endroit où le détail d'une version se lit sur le site. `--verify-tag` n'est pas une précaution de style : sans lui, `gh` crée le tag manquant sur la pointe de la branche par défaut, qui n'est pas forcément le commit voulu. Pas d'option `changelog.sh --section` pour extraire la section : l'agent la recopie depuis le fichier qu'il vient d'engendrer. Si ce geste devient fréquent, c'est le moment d'en ajouter une.

Le tag d'abord, comme dans ce dépôt : c'est lui qui fait exister la section, et sa date vient du commit tagué. Rien ne régénère automatiquement : un job qui commiterait sur `main` contournerait sa protection. Entre le tag et la quatrième étape, `--verifier` échoue sur toute PR : c'est le rappel, et la régénération peut se faire dans la PR qui échoue.

Un déploiement à chaque push sur `main` vit dans son propre workflow et ignore le tag. Un déploiement à la release se déclenche sur le tag (`on: push: tags: ['v*']`, ou `$CI_COMMIT_TAG` sur GitLab). `changelog.yml` ne réagit pas aux tags.

### Passer un projet v2 au CHANGELOG engendré

Le scaffold est additif : relancer `init-project` avec les mêmes flags ajoute `changelog.sh`, et signale que `.ci/check-changelog.sh` est encore là. Il recrée aussi ce que le projet a supprimé, `design/` compris : si le projet l'a retiré, relancer avec `--no-design` (le script prévient avant de le recréer). Le reste se fait à la main, dans cet ordre :

1. **Décider du sort du CHANGELOG écrit à la main.** `bash changelog.sh` le remplace en entier. Soit taguer après coup les versions passées (`git tag -a vX.Y.Z <sha>`), pour qu'elles réapparaissent depuis les commits, soit accepter un historique qui commence au premier tag. Avant de taguer, `bash changelog.sh --plage $(git rev-list --max-parents=0 HEAD) HEAD` liste les commits sans type, qui n'apparaîtront pas.

   **Le message d'un tag annoté n'entre pas dans le CHANGELOG** : `changelog.sh` ne lit que les sujets de commit. Recopier l'ancien détail d'une version dans `git tag -a` le garde dans le tag et dans la Release de la forge, pas dans `CHANGELOG.md`, qui n'aura pour cette version que les lignes tirées de ses commits typés. Une Release par version passée (`gh release create vX.Y.Z --verify-tag --notes-file <ancien détail>`), et une ligne dans le README du projet qui y renvoie, évitent que ce détail se perde.
2. Supprimer `.ci/check-changelog.sh`.
3. Remplacer `.github/workflows/changelog.yml` par le modèle de `templates/`. Sur GitLab, remplacer les seuls jobs `verifie:*` de `.gitlab-ci.yml` et ajouter `verifie:commits` : le fichier porte peut-être d'autres jobs.
4. Template de PR/MR : remplacer la case CHANGELOG et le commentaire `skip-changelog` par ceux du modèle. Sans `design/`, retirer la case `design/contexte.md`.
5. `AGENTS.md` : la ligne « Une PR est prête », la ligne « Une version est à publier », la ligne « Avant d'ouvrir une PR », les lignes « Préfixes de commit » et « Fusion » de la section Git, la section « Publier une version ».
6. `docs/README.md` : la section « Le CHANGELOG ». Si le fichier est remplacé par le modèle plutôt que retouché, remettre la date d'origine sur la ligne « Créé le » : le modèle y met la date du jour.
7. `.gitattributes` : retirer `CHANGELOG.md merge=union`.
8. Côté forge : squash imposé, message = titre de PR (voir le tableau ci-dessus), le label `adr-non-structurant` créé, le label `skip-changelog` supprimé, le job gardé en check requis. Sur GitHub, depuis le dossier du projet :

   ```bash
   gh api -X PATCH 'repos/{owner}/{repo}' -F allow_merge_commit=false -F allow_rebase_merge=false -F allow_squash_merge=true -f squash_merge_commit_title=PR_TITLE -f squash_merge_commit_message=PR_BODY
   gh label create adr-non-structurant --description "Faux positif du contrôle ADR : rien de structurant"
   gh label delete skip-changelog --yes
   ```

   `gh` remplace `{owner}` et `{repo}` par le dépôt du dossier courant, et les guillemets simples valent pour bash comme pour PowerShell. `-F` passe `true` et `false` en booléens, `-f` en chaînes. Seul `squash_merge_commit_title=PR_TITLE` compte pour le CHANGELOG, qui ne lit que le sujet. `PR_BODY` garde la description de la PR dans le corps du commit, `BLANK` le laisse vide. Le check requis se règle dans l'interface (Settings › Branches).
9. `bash changelog.sh`, puis `bash changelog.sh --verifier`, dans une PR `chore: CHANGELOG engendré` : elle ne change rien pour qui utilise le projet, et reste hors du CHANGELOG.

Un projet né en 3.0.0 n'a qu'une chose à rattraper : quand GitHub affiche « Node.js 20 is deprecated », remplacer `actions/checkout@v4` par `actions/checkout@v7` dans `.github/workflows/changelog.yml` (deux lignes). Un projet v2 l'obtient avec l'étape 3.

**Un projet né en 3.1.0, ou migré en 3.1.0, se met à niveau 3.2.0 ainsi**, dans une PR `chore:` :

1. Recopier `changelog.sh` depuis `templates/`, puis `bash changelog.sh` : les rubriques Documentation et Interne quittent les sections publiées, et `security:` devient un type reconnu.
2. `AGENTS.md` : les lignes « Préfixes de commit et titres de PR » et « Une PR est prête », la phrase « Lire le contenu du diff… » de la ligne « Avant d'ouvrir une PR », l'étape 5 de « Publier une version ».
3. Template de PR ou de MR : la case du titre, le commentaire des types, la phrase « Elle ne lit que les chemins du diff… », et la case `design/contexte.md` à retirer si le projet n'a pas de `design/`.
4. `docs/README.md` : le paragraphe Git Bash sous les contrôles locaux, et la parenthèse qui remplace le tiret cadratin de la ligne `settings.json`.
5. Facultatif : le commentaire du job `commits` dans `.github/workflows/changelog.yml`.
6. Aux relances suivantes, `--no-design` si `design/` a été retiré.

### La question « Décision structurante »

Le déclencheur ADR d'`AGENTS.md` a un angle mort : aucun diff ne dit qu'une décision vient d'être tranchée. Le template de PR/MR pose donc la question à chaque ouverture, avec deux cases, `Non` et `Oui, un ADR est ajouté`, et la liste des critères en commentaire.

`.ci/check-adr.sh` lit la réponse dans la description, que la config CI lui passe par `PR_BODY` :

| Réponse | Résultat |
|---|---|
| aucune case, ou les deux | échec : la question n'a pas de réponse |
| `Non`, sans signal dans le diff | passe |
| `Non`, alors que le diff touche une dépendance, une migration ou crée un module | échec, sauf label `adr-non-structurant` |
| `Oui` avec un nouveau `docs/adr/NNNN-*.md` dans le diff | passe |
| `Oui` sans nouvel ADR | échec |

Les trois signaux, lus dans le diff :

| Signal | Ce qui le déclenche |
|---|---|
| Dépendance | un manifeste modifié (`package.json`, `pubspec.yaml`, `composer.json`, `requirements*.txt`, `pyproject.toml`, `go.mod`, `Cargo.toml`, `pom.xml`, `build.gradle`, `Gemfile`, `*.csproj`). Les fichiers de verrou sont exclus, ils bougent à chaque réinstallation |
| Schéma de données | un fichier sous `migration/` ou `migrations/`, un `schema.prisma`, un `.sql` |
| Nouveau module | un dossier absent de la base sous `src/`, `lib/`, `app/`, `apps/`, `packages/` ou `modules/` |

Ces motifs par défaut couvrent les stacks courantes (Node, Flutter, PHP, Python, Go, Rust, Java, Ruby, .NET, Prisma, Django, Rails, Alembic, Liquibase), parce que la stack n'est souvent pas choisie au moment du scaffold. Le jour où elle l'est et qu'un outil range ses fichiers ailleurs, `.ci/adr-signaux.txt` ajoute des motifs, une ligne par motif, sans toucher au script :

```
dependance ^backend/deps\.edn$
schema     ^supabase/migrations/
module     features
```

Les lignes s'ajoutent aux défauts, jamais à leur place. Une ligne sans motif est ignorée avec un avertissement, elle deviendrait sinon une alternative vide qui refuserait tous les `Non`. Le fichier est livré sans ligne active, et `AGENTS.md` porte le déclencheur « la stack est choisie ».

Un signal ne prouve pas qu'une décision a été prise, il oblige à trancher. Une montée de version de dépendance déclenche le premier sans rien de structurant, d'où le label `adr-non-structurant`, à créer côté forge. Un `Non` coché à tort sans aucun de ces signaux passe encore, la relecture rattrape ce qui reste. Le cas réel : dans vinted-bot, le schéma a changé par un `ALTER TABLE` écrit dans `bot.py`, et aucun signal ne s'est levé. Les signaux ne lisent que les chemins du diff, et c'est délibéré : détecter un schéma par le contenu demanderait de connaître chaque ORM et chaque langage. L'angle mort est donc dit là où l'on tranche, dans la ligne « Avant d'ouvrir une PR » d'`AGENTS.md`, pour l'agent qui propose la réponse, et dans le commentaire du template, pour l'humain qui coche. Sur GitHub, le workflow se relance quand la description change (`edited`) ; GitLab ne relance rien sur une modification de description, il faut relancer le job.

En local : `PR_BODY="$(cat description.md)" bash .ci/check-adr.sh main`.

> ⚠️ **Un job rouge ne bloque rien par défaut.** Le déclarer *required status check* (GitHub, Settings › Branches) ou cocher *Pipelines must succeed* (GitLab, Settings › Merge requests). Régler la fusion en squash, message = titre de PR (voir [La protection du CHANGELOG](#la-protection-du-changelog)). Et créer le label `adr-non-structurant`, qui lève un faux positif du contrôle ADR (une montée de version de dépendance, par exemple) : GitHub, onglet Issues › Labels › New label ; GitLab, Manage › Labels › New label. Sans lui, un signal à tort n'a pas d'autre issue que cocher « Oui » sur une décision qui n'en est pas une.

### OWASP : une section par référentiel

Un monorepo a deux surfaces d'attaque : `apps/web` et `apps/backend` relèvent du Top 10 web, `apps/mobile` du Mobile Top 10. Les deux checklists tiennent dans un seul `docs/security/owasp.md` - la règle du `CLAUDE.md` global étant indexée sur ce chemin littéral, la scinder en deux la désactiverait.

D'où une idempotence au niveau de la **section**, et non du fichier :

| Commande | Contexte | Résultat |
|---|---|---|
| `init-project --web --github` | projet neuf | section Web |
| `init-project --mobile --github` | projet neuf | section Mobile seule |
| `init-project --mobile --github` | fichier ayant déjà le Web | **ajoute** Mobile, conserve Web |
| `init-project --web --mobile --github` | projet neuf | les deux sections, un seul lancement |
| la même, relancée | — | rien |

Le repère est la première colonne du tableau (`| A01 `, `| M1 `) : la seule chose qui ne bouge jamais. Les colonnes « État » et « Où c'est traité » sont celles que tu remplis, et le script ne les lit même pas.

**Fichiers générés par une version antérieure.** Ils portent le référentiel dans leur titre principal, sans `##` au-dessus du tableau. Y ajouter une seconde checklist donnerait un titre qui ment sur le contenu, donc deux retouches ont lieu à ce moment-là :

1. un titre `## Web - …` inséré au-dessus du tableau existant
2. le titre principal ramené à `# Sécurité - OWASP`, **uniquement s'il est resté au caractère près celui que le script avait écrit**

La seconde repose sur une comparaison d'égalité stricte, sans motif ni joker : la moindre retouche de ta part - un accent, un tiret long, un mot ajouté - et ta version est conservée. C'est la seule ligne existante que le script peut réécrire, et uniquement dans le cas où il n'y a rien de toi à perdre.

Avant toute modification d'un `owasp.md` préexistant, une copie est prise : un échec le restaure à l'octet près.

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

## Garanties

**Idempotent** - relancer le script ne modifie aucun fichier existant. Les entrées `.gitignore` et `.gitattributes` sont comparées en ligne entière et en littéral (`grep -qxF`), donc pas de doublon ni de faux positif sur une sous-chaîne.

Une seule exception, assumée : `docs/security/owasp.md` **s'enrichit** au lieu d'être figé. L'idempotence y porte sur la section et non sur le fichier - relancer avec un autre référentiel ajoute la checklist manquante, relancer avec le même ne fait rien. Aucune ligne existante n'est lue ni réécrite.

**Atomique** - toute erreur déclenche un rollback : fichiers créés supprimés, dossiers retirés dans l'ordre inverse de création, entrées `.gitignore` et `.gitattributes` retirées, fichiers préexistants enrichis restaurés depuis une copie prise avant modification, `.git/` supprimé s'il a été initialisé par le script. Un `design/` ou un `docs/` préexistant n'est jamais touché.

**Robuste** - `set -Eeuo pipefail`. Le `E` (errtrace) propage le trap `ERR` aux fonctions et sous-shells : sans lui, une erreur dans une fonction sortirait sans déclencher le rollback.

**Portable** - aucun appel à `sed`, donc aucune détection d'OS : son option `-i` exige un argument sur BSD (macOS) et n'en accepte pas sur GNU. Les réécritures de fichier passent par `awk` puis `mv`. Un test statique de la suite refuse toute réintroduction de `sed`. Fonctionne tel quel sur macOS, Linux et Windows (Git Bash).

**Sécurisé** - refuse de s'exécuter depuis `~` ou `/`.

## Domaine de validité

Ce dépôt est conçu pour une personne à la fois. Ce n'est pas un défaut, c'est une hypothèse — mais elle n'était écrite nulle part, et c'est le genre de chose qu'on découvre le jour où quelqu'un d'autre clone.

| Choix | Tient à une personne | S'effrite à plusieurs |
|---|---|---|
| Titre de PR = ligne du CHANGELOG | tu écris le titre et tu fusionnes | chacun peut retoucher le titre dans la boîte de squash, après le contrôle : le filet sur `main` le signale, mais le commit est déjà là |
| Numérotation des ADR | `0002` suit `0001` | deux branches créent chacune `0002`, avec des noms de fichier différents : git ne signale le conflit que sur l'index |
| Relancer le script pour rattraper | tu sais ce que tu as tapé | personne ne sait avec quels flags le projet a été créé — d'où le refus qui les relit sur le disque, qui est un palliatif, pas une solution |
| Commit initial local, sans remote | tu pousses quand tu veux | rien ne garantit que le dépôt distant existe, ni qu'il porte le même contenu |
| `--no-docs` tout ou rien | ton projet, ton choix | aucune granularité pour une équipe qui voudrait les ADR sans l'OWASP |

Aucun de ces points n'est corrigé, et c'est délibéré : ce serait du travail pour un besoin qui n'existe pas. Ils sont listés pour qu'un ajout futur sache contre quoi il se heurte — et pour que la première personne à travailler à deux sur un projet généré ne l'apprenne pas dans un conflit de merge.

## Ce que le script ne fait pas

- **Aucun remote, aucun push.** Le commit initial reste local. Créer le dépôt distant et le lier est une décision qui t'appartient.
- **Aucune stack.** Ni `npm init`, ni framework, ni gestionnaire de paquets : le script ne présume pas de la techno. Il pose la structure de cadrage, tu poses le code.
- **Aucune instruction propre au projet.** `AGENTS.md` porte les règles de maintenance, pas la description de ta stack. Lancer `/init` une fois celle-ci en place — voir [AGENTS.md, et CLAUDE.md comme pont](#agentsmd-et-claudemd-comme-pont).
- **Aucun `git add` sur un dépôt existant.** Les fichiers sont créés sur le disque, l'index n'est pas touché : c'est à toi de relire puis d'ajouter.
- **Aucune mise à jour rétroactive.** Un projet généré ne suit pas les versions suivantes du script. Relancer `init-project` dedans **ajoute ce qui manque et ne touche à rien d'autre** — c'est le seul rattrapage, et il est volontairement additif : un projet né en v1.0.0 récupère l'`AGENTS.md` de la v1.1.0, ses fichiers d'origine restent dans leur version d'origine, et le mélange est un état normal.

  Une relance **redonne les mêmes flags qu'à la création** : `--web --gitlab` dans un projet GitLab. C'est justement parce que la relance est le mécanisme de rattrapage que les options ne peuvent plus avoir de défaut — c'est là qu'on oublie un flag tapé six mois plus tôt, et un défaut y répondait par un `.github/` en trop. Si les flags contredisent ce qui est déjà là, le script obéit et le signale :

  ```
  ⚠️  --github demandé, mais ce projet porte déjà une config GitLab.
      Les deux vont cohabiter. Si c'est une faute de frappe, arrête ici.
  ```

  Le repère est le fichier généré (`.gitlab-ci.yml`, `.github/workflows/changelog.yml`), jamais le dossier : un `.github/` existe dans quantité de dépôts pour `dependabot.yml` ou `CODEOWNERS`, et le prendre pour un signal ferait crier au faux positif sur un projet GitLab parfaitement sain.

  Un scaffold est un point de départ, pas une dépendance. Le jour où il sait réécrire les fichiers d'un projet, il faut arbitrer entre ta version et la sienne : un `CLAUDE.md` personnalisé devient un conflit à résoudre, et l'outil se met à réclamer quelque chose au projet au lieu de lui donner. La structure est posée une fois ; ensuite le projet vit sa vie.

## Ce qui mérite sa place

Chaque fichier généré est un fichier à maintenir, multiplié par le nombre de projets. Le script en pose vingt et un. Aucun n'a été ajouté à la légère — et c'est exactement comme ça qu'un outil s'alourdit : jamais par une mauvaise décision, toujours par une suite de bonnes.

D'où une règle d'entrée, du même ordre que celle des options :

> **Un fichier entre dans le scaffold s'il porte un déclencheur d'`AGENTS.md`, s'il est un contrôle CI, ou s'il rend l'un des deux applicable.**

Elle se vérifie sur l'inventaire complet :

| Fichier | Ce qui le justifie |
|---|---|
| `docs/architecture.md` | déclencheur « une couche ou une dépendance apparaît » |
| `docs/security/owasp.md` | déclencheur « une feature touche l'auth ou des données » |
| `docs/adr/` | déclencheur « une décision est tranchée » |
| `docs/adr/nouvel-adr.sh` | rend ce déclencheur applicable en une commande |
| `design/contexte.md` | déclencheur « une maquette introduit une valeur absente » |
| `CHANGELOG.md` | déclencheur « une version est à publier », et l'objet du contrôle |
| `changelog.sh` | rend ce déclencheur applicable en une commande, et porte les contrôles du titre et des commits |
| `.ci/check-adr.sh` | rend le déclencheur « une décision est tranchée » vérifiable à la PR |
| `.ci/adr-signaux.txt` | adapte ce contrôle à la stack sans modifier le script |
| `.github/` · `.gitlab/` | ce qui déclenche le contrôle, et le rappelle à l'ouverture |
| `AGENTS.md` | porte les déclencheurs et les conventions git |
| `CLAUDE.md` | le pont sans lequel aucun agent ne les lit |
| `docs/README.md` · `brief/README.md` | disent quand ouvrir les précédents |
| `.gitattributes` · `.gitignore` · `.gitkeep` | infrastructure, pas du contenu |

**Un futur ajout se mesure à cette table.** Un « helper de release », un modèle de rapport, un fichier de configuration d'outil : aucun ne passerait, et c'est le but.

> ⚠️ **La seule exception, et elle est connue.** Le `settings.json` du dossier `.claude/` est généré à `{}`. Aucun déclencheur, aucun contrôle : c'est un `.gitkeep` sous un nom qui promet une configuration. Soit il porte quelque chose, soit il dit ce qu'il est. La règle sert précisément à faire remonter ce genre de chose.

Le décompte des fichiers commités est figé dans la suite de tests : vingt aujourd'hui. Ce test échoue à chaque ajout : c'est voulu, c'est le moment où on se demande si le dernier fichier valait sa place.

## Les modèles

Le contenu généré vit dans `templates/`, à côté du script. Une seule règle à retenir :

**Le chemin du modèle est le chemin généré.**

```
templates/docs/architecture.md   ->  docs/architecture.md
templates/.github/workflows/…    ->  .github/workflows/…
templates/.gitlab-ci.yml         ->  .gitlab-ci.yml
```

Pas de table de correspondance à consulter, et un test statique interdit toute dérive.

L'unique exception est `docs/security/owasp-*.md` : trois fragments — un en-tête et deux référentiels — assemblés en un seul `owasp.md`. Ils sont rangés là où ce fichier atterrit.

### Les marqueurs

Deux, et deux seulement :

| Marqueur | Remplacé par |
|---|---|
| `{{PROJET}}` | Le nom du dossier courant |
| `{{DATE}}` | La date du jour, `AAAA-MM-JJ` |

La substitution est **littérale** (`index`/`substr` en awk, pas `gsub`) : dans un remplacement awk, `&` désigne le motif trouvé, et un projet nommé `client & co` produirait une sortie corrompue. Un test couvre ce cas.

Le `${{ }}` des workflows GitHub n'est pas touché — seuls les deux marqueurs ci-dessus sont reconnus.

### Le script doit rester dans son dépôt

Il lit ses modèles à côté de lui. Un `init-project.sh` copié seul refuse de démarrer, avec un message explicite et sans rien créer.

L'appel par lien symbolique fonctionne : le script suit les liens jusqu'à sa vraie position avant de chercher `templates/`.

> `templates/.github/workflows/` n'est pas exécuté par GitHub Actions : seul le `.github/workflows/` **à la racine** du dépôt l'est.

## Version et CHANGELOG

`VERSION` est déclarée en tête de `init-project.sh` et inscrite dans le message du commit initial de chaque projet généré :

```
init: structure projet - mon-projet (init-project v1.0.0)
```

Aucun fichier en plus, et n'importe quel projet peut dire avec quelle version il est né.

**La version parle de ce qui est généré, pas du code du script.** C'est contre-intuitif mais c'est la seule règle utile ici :

| Changement | Effet |
|---|---|
| Refactor interne, sortie inchangée | Rien |
| Un modèle modifié | Mineure |
| Un fichier généré renommé ou supprimé | Majeure |
| Le contrat de la ligne de commande rompu | Majeure |

L'extraction des modèles, par exemple, n'a pas bougé la version : la sortie était identique octet pour octet.

La dernière ligne a été ajoutée en v2.0.0, et elle comble un trou : les trois premières ne parlent que des fichiers générés, alors que la ligne de commande est l'autre chose que l'on consomme. Rendre `--web` et `--github` obligatoires ne change pas un seul octet de ce qui est produit — mais `init-project` nu ne produit plus rien, et tout alias ou script qui l'appelait casse. Sans cette ligne, ce palier n'était justifiable par aucune règle écrite.

### VERSION et tag ne peuvent pas diverger

Rien n'empêcherait de taguer `v1.1.0` en laissant `VERSION="1.0.0"` dans le script. Les projets générés mentiraient alors sur leur origine — et cette mention est leur seul lien vers la version qui les a créés.

```bash
bash verifier-version.sh
```

Deux règles, pas une :

| Situation | Attendu |
|---|---|
| Le commit porte un tag | `VERSION` doit valoir **exactement** ce tag |
| Sinon | `VERSION` doit être **supérieure ou égale** au dernier tag |

La seconde règle autorise la seule séquence viable : modifier `VERSION`, commiter, puis poser le tag. Exiger l'égalité en permanence l'interdirait.

Un job CI le vérifie à chaque push, avec `fetch-depth: 0` — sans les tags, le contrôle passerait toujours.

### Le CHANGELOG s'engendre

`CHANGELOG.md` n'est pas écrit à la main. Il est reconstruit depuis les messages de commit :

```bash
bash changelog.sh              # écrit CHANGELOG.md
bash changelog.sh --verifier   # compare sans écrire, sort 1 si périmé
```

C'est possible parce que tous les commits suivent la convention `type: sujet`. Les types sont rangés en rubriques Keep a Changelog (`feat` dans Ajouté, `fix` dans Corrigé, `refactor` et `perf` dans Modifié, `security` dans Sécurité), et un type absent de la table n'apparaît pas. C'est un filtre, pas un oubli : `docs`, `test`, `ci`, `chore` et `release` sont reconnus mais tenus hors table, parce qu'ils ne changent rien pour qui utilise le script (voir [Publier une version](#publier-une-version)).

**Dans ce dépôt, un modèle modifié change le produit.** Il prend donc `feat`, `fix` ou `refactor`, jamais `docs`, même quand le modèle est un fichier de documentation : c'est ce que les projets générés reçoivent, et c'est la même logique que la règle de version (un modèle modifié fait une mineure). `docs:` reste pour le README de ce dépôt.

**Seules les versions taguées y figurent.** Il n'y a pas de section « Non publié » : elle aurait recopié `git log` à l'identique, sans rien y ajouter, et surtout elle aurait changé à chaque commit — obligeant à régénérer le fichier en permanence.

La conséquence est ce qui rend le dispositif supportable :

| | |
|---|---|
| Un commit ordinaire | ne change rien à la sortie, **rien à régénérer** |
| Un tag posé | fait apparaître une section, on régénère une fois |

Le travail en cours se lit dans `git log`, où il est déjà.

Un job CI lance `--verifier` à chaque push et **échoue si le fichier a divergé**. Comme la sortie ne bouge qu'aux versions, ce contrôle ne coûte rien au quotidien — il sert à attraper une édition à la main du fichier.

> Le job utilise `fetch-depth: 0` : par défaut, `actions/checkout` ne récupère qu'un commit et aucun tag, et la comparaison échouerait systématiquement.

Un commit qui ne touche que `CHANGELOG.md` est exclu du CHANGELOG — sans quoi le fichier serait périmé au moment même où on le commite.

`--verifier` retire les `\r` du fichier avant de comparer. Sous Windows avec `core.autocrlf=true`, et sans règle `eol` dans le `.gitattributes` du projet, la copie de travail est en CRLF alors que l'index est en LF : le contenu commité est identique, et l'alerte était fausse. Le `.gitattributes` généré (`* text=auto eol=lf`) l'évite déjà dans un projet neuf ; la comparaison sans `\r` couvre aussi un projet dont le `.gitattributes` existait avant le scaffold, que le script ne réécrit pas.

Les projets générés reçoivent ce même fichier, copié par `init-project` depuis `templates/changelog.sh`. Les deux copies sont identiques octet pour octet, et un test y veille : une correction faite d'un seul côté donnerait aux projets un générateur que ce dépôt ne teste plus. `--titre` et `--plage` servent à leur CI (voir [La protection du CHANGELOG](#la-protection-du-changelog)) ; ce dépôt fusionne en fast-forward et n'en a pas l'usage.

### Publier une version

```bash
# 1. le travail lui-même
git commit -am "feat: ..."

# 2. le palier, dans son propre commit
#    (décider mineure ou majeure, éditer VERSION dans init-project.sh)
git commit -am "release: 2.0.0"

# 3. le tag, sur ce commit-là
git tag -a v2.0.0 -m "..."

# 4. le CHANGELOG, que le tag vient de faire exister
bash changelog.sh
git commit -am "docs: CHANGELOG v2.0.0"
```

Le tag se pose **avant** la régénération : c'est lui qui fait exister la section.

**Pourquoi le bump a son propre commit.** Le tag pointe alors sur un commit dont tout le contenu dit « ceci est la release », et le commit de feature reste transportable — cherry-pickable ailleurs sans traîner un numéro de version qui n'a de sens que sur `main`.

**Pourquoi `release:` et pas `chore:`.** À l'origine, parce que `chore` était rangé dans une rubrique *Interne*, et le bump y produisait une ligne qui ne disait rien :

```
## [1.2.0] - 2026-08-31      ← le titre porte déjà la version
### Interne
- VERSION 1.2.0              ← et cette ligne la répète
```

Depuis la v3.2.0, `chore` est lui aussi hors du CHANGELOG, et les deux types y ont le même effet. `release` reste le type du bump : il distingue dans `git log` le commit que porte le tag, et l'`AGENTS.md` des projets le nomme.

> ⚠️ **Ne pas ajouter `release` aux `RUBRIQUES`** par souci d'exhaustivité : c'est précisément son absence qui le rend utile. La v3.2.0 a sorti `docs`, `test`, `ci` et `chore` de la table, en sachant ce que ça coûtait : leurs lignes ont quitté les versions déjà publiées, `chore: ajouter .gitattributes (eol=lf)` en v1.0.0 compris. Elles restent dans `git log` et sous leurs tags.

## Après avoir modifié le script

Dans cet ordre, depuis le dépôt :

```bash
cd ~/Studio/studio-scripts

# 1. Syntaxe - ne lance rien, vérifie seulement que le script est valide
bash -n init-project.sh

# 2. Linter - attrape les pièges bash classiques (quoting, tests, expansions)
shellcheck init-project.sh test-init-project.sh changelog.sh verifier-version.sh

# 3. Suite de tests - 361 cas, dans un dossier temporaire, sans effet sur tes projets
bash test-init-project.sh init-project.sh

# Sous Git Bash (Windows), forcer les vrais liens symboliques :
MSYS=winsymlinks:nativestrict bash test-init-project.sh init-project.sh

# 4. Commit une fois les trois au vert
git add init-project.sh
git commit -m "..."

```


> ⚠️ **Sous Git Bash, un test se saute en silence.** Le cas « appel par lien
> symbolique » ne s'exécute que si `ln -s` produit un vrai lien : sans droits
> administrateur ni mode développeur, Windows copie le fichier, `[ -L ]` est
> faux, et la suite affiche « test sauté » au milieu de deux cents lignes
> vertes. C'est par là qu'une invocation du script sans ses flags obligatoires
> est passée jusqu'en CI, où Ubuntu et macOS l'ont attrapée. D'où la seconde
> commande : elle fait tourner la suite dans les mêmes conditions que la CI.
>
> Le décompte final le dit aussi : un cas passe de réussi à sauté, et le
> total, lui, ne bouge pas.
Si un outil manque, voir [Prérequis](#prérequis).

La suite de tests se termine par un décompte et sort en code 1 si un cas échoue - utilisable tel quel dans un hook ou une CI.

### Quand un test échoue

Un échec ne dit pas de quel côté est l'erreur : le script peut être en cause, le test aussi. Vérifier l'assertion avant de modifier le script.

### Après une modification d'un modèle

Les modèles vivent dans `templates/`, plus dans le script — voir [Les modèles](#les-modèles). Modifier le contenu généré ne demande plus de toucher au bash.

En revanche, certains tests vérifient ce contenu : nombre de piliers, lignes du tableau OWASP, valeurs de la section Git, absence de techno codée en dur. Ajouter un pilier, une ligne OWASP ou une convention demande toujours de mettre à jour l'assertion correspondante dans `test-init-project.sh`.

## Tester une modification sans commiter

```bash
cd $(mktemp -d)
bash ~/Studio/studio-scripts/init-project.sh
tree -a -I '.git'
```
