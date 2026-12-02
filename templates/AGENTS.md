# AGENTS.md - {{PROJET}}

Instructions pour les agents de code travaillant sur ce projet.

Chaque règle ne s'applique que si le fichier concerné existe. Un projet créé
sans `docs/` n'est pas concerné par les règles qui le mentionnent.

## Au démarrage, une seule fois

Si `brief/` contient des documents et que `docs/architecture.md` est encore au
modèle - ses sections vides - proposer un premier jet à partir du brief.
Marquer chaque supposition comme telle : `hypothèse à confirmer`.

Proposer, pas décider. Le contenu se relit avec le client.

## Déclencheurs

| Quand | Quoi mettre à jour |
|---|---|
| Une décision technique structurante est tranchée | `bash docs/adr/nouvel-adr.sh "titre de la décision"`, puis remplir les quatre sections du fichier créé |
| Une feature touche l'authentification, des données personnelles ou des entrées non fiables | la ligne correspondante de `docs/security/owasp.md`, colonne « Où c'est traité » renseignée avec le fichier réel |
| Une couche, un module ou une dépendance externe apparaît | relire `docs/architecture.md` et vérifier si une réponse déjà écrite est devenue fausse |
| Une maquette introduit une couleur, un espacement ou un composant absent du design system | `design/contexte.md`, avant de terminer |
| Une PR est prête | son titre au format `type: sujet`. Pour `feat`, `fix`, `refactor`, `perf` et `security`, le rédiger pour le lecteur du CHANGELOG : c'est la ligne qui y entrera. `CHANGELOG.md` ne s'édite jamais à la main |
| Une version est à publier | suivre « Publier une version » ci-dessous |
| La stack est choisie, ou un outil range ses dépendances, migrations ou modules hors des emplacements usuels | vérifier que `.ci/adr-signaux.txt` les couvre, sinon y ajouter la ligne |
| Avant d'ouvrir une PR | proposer à l'humain Oui ou Non à « Décision structurante », avec la raison tirée du diff et des critères du template, et attendre sa réponse avant de cocher. Lire le contenu du diff, pas seulement ses chemins : la CI ne voit un changement de schéma que dans une migration, un `.sql` ou un `schema.prisma`, pas un `ALTER TABLE` écrit dans le code. Pas à la création de la branche : rien n'y est encore tranché |

## Interdits

**Ne jamais cocher une ligne OWASP sans pointer un fichier réel.** Une case
cochée sans référence au code est décorative et ne passe aucun audit. Une ligne
« à faire » est une information honnête ; une ligne « fait » sans preuve est un
mensonge qui ne se voit plus.

**Ne pas remplir `docs/security/owasp.md` au démarrage.** Il est vide parce que
rien n'a encore été construit. C'est l'état normal d'un projet neuf.

**Ne jamais rédiger un ADR pour une décision qui n'a pas été prise.** Un ADR
consigne un arbitrage réel et les options écartées, pas une intention.

## Git

| Quoi | Valeur |
|---|---|
| Branche d'intégration | `main`. On n'y développe jamais. |
| Nom de branche | `type/description` : description en français, en minuscules, mots séparés par des tirets. |
| Types | `feat`, `fix`, `docs`, `refactor`, `test`, `chore` - les mêmes que les préfixes de commit. |
| Préfixes de commit et titres de PR | Les six types, plus `perf`, `ci`, `security` pour une faille corrigée, et `release` pour un bump de version. Entrent au CHANGELOG : `feat`, `fix`, `refactor`, `perf`, `security`. Les autres sont acceptés et restent hors du CHANGELOG. Un type inconnu est refusé par la CI. |
| Fusion | Squash uniquement : le titre de la PR devient le commit sur `main`, puis la ligne du CHANGELOG. |
| Premier push | `main` seule, avant toute autre branche : `git push -u origin main`. Sur un dépôt distant vide, la forge peut retenir comme branche par défaut une autre branche poussée en même temps. Si c'est arrivé, remettre `main` dans les réglages du dépôt. |
| Avec une issue | Le numéro s'insère après le type : `feat/12-carte-pays`. |
| Où travailler | Un worktree par branche, rangé dans `.claude/worktrees/`. |

Le worktree n'est pas un détail de confort : plusieurs sessions peuvent
travailler en même temps sur ce dépôt, et changer de branche dans le dépôt
principal déplace le sol sous celle qui y travaillait déjà.

## Publier une version

`CHANGELOG.md` est engendré par `bash changelog.sh` depuis les commits de
`main`, pour les seules versions taguées. Le tag est posé et poussé par
l'humain ; l'agent prépare et propose.

1. Proposer le palier d'après les types depuis le dernier tag : un `!` donne
   une majeure, un `feat` une mineure, sinon un correctif. L'humain tranche.
2. Si le projet porte son numéro dans un fichier (`package.json`,
   `pubspec.yaml`…), une PR `release: x.y.z` qui le monte. Sinon, rien.
3. L'humain pose `git tag -a vx.y.z` sur le commit de `main` et le pousse.
4. Branche `docs/changelog-vx.y.z`, `bash changelog.sh`, PR
   `docs: CHANGELOG vx.y.z`.
5. Une fois cette PR fusionnée, la Release de la forge : c'est là que le
   détail d'une version se lit sur le site. L'agent prépare les notes, la
   section de `CHANGELOG.md` pour cette version sans son titre ; l'humain
   publie. Sur GitHub :
   `gh release create vx.y.z --verify-tag --title vx.y.z --notes-file <notes>`.
   Sans `--verify-tag`, un tag absent du dépôt distant serait créé sur la
   branche par défaut. Sur GitLab : Deploy › Releases › New release.

Entre le tag et cette PR, la vérification du CHANGELOG échoue sur toute PR :
c'est le rappel. Un déploiement à chaque push sur `main` n'est pas une
release ; un déploiement à la release se déclenche sur le tag
(`on: push: tags: ['v*']` sur GitHub, `rules: - if: $CI_COMMIT_TAG` sur
GitLab).

## Le dossier brief/

`brief/` contient les documents du client et n'est pas versionné. Tu peux les
lire, c'est tout l'intérêt du dossier. Mais ne recopie jamais leur contenu dans
un fichier commité sans accord explicite : ces documents ne t'appartiennent pas
et n'ont pas à entrer dans un dépôt que le client pourrait cloner.
