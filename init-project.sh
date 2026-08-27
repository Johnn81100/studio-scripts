#!/usr/bin/env bash
set -Eeuo pipefail
# ============================================================================
# init-project.sh - Structure de base d'un nouveau projet
# Usage : init-project [--mobile] [--no-docs]   (depuis la racine du projet)
#
# Crée : design/ (contexte + maquettes), docs/ (piliers, OWASP, ADR),
#        .claude/, .gitattributes, .gitignore, puis initialise git.
#
# Idempotent : relançable sans risque, tout fichier déjà présent est conservé.
# Transactionnel : la moindre erreur déclenche un rollback complet.
# ============================================================================

# ----------------------------------------------------------------------------
# État du rollback
# Chaque création est enregistrée ici au fur et à mesure. En cas d'erreur,
# rollback() se sert de ces listes pour défaire exactement ce qui a été fait -
# et rien d'autre. Un fichier déjà présent avant le lancement n'y entre jamais.
# ----------------------------------------------------------------------------
CREATED_FILES=()
CREATED_DIRS=()
ADDED_GITIGNORE_ENTRIES=()
GIT_INITIALIZED=false

# ----------------------------------------------------------------------------
# remove_gitignore_entry - retire une ligne du .gitignore
#
# Comparaison en ligne entière et en littéral (-x -F) : les points et les
# slashes du chemin ne sont pas interprétés comme du regex, et une entrée
# voisine qui contiendrait la même sous-chaîne n'est pas touchée.
# Le `|| true` couvre le cas où le .gitignore se retrouve vide : grep -v sort
# en code 1 quand il n'affiche rien, ce qui ferait échouer le rollback sous
# `set -e`.
# ----------------------------------------------------------------------------
remove_gitignore_entry() {
  local entry="$1"
  [ -f ./.gitignore ] || return 0
  local tmp
  tmp=$(mktemp)
  grep -vxF "$entry" ./.gitignore > "$tmp" || true
  mv "$tmp" ./.gitignore
}

# ----------------------------------------------------------------------------
# rollback - remet le projet dans son état initial
#
# Arguments (fournis par le trap) : $1 = ligne fautive, $2 = commande fautive.
# Sans eux, un échec dont la commande ne dit rien sur stderr ne laisserait
# aucune trace de sa cause - or le rollback efface tout derrière lui, donc ce
# message est la seule chose qui subsiste.
#
# Ordre important : les entrées .gitignore d'abord (tant que le fichier
# existe encore), puis les fichiers, puis les dossiers en ordre inverse de
# création, puis .git en dernier.
#
# Cet ordre inverse fait sortir les parents avant leurs enfants (./design est
# empilé après ./design/maquettes). Sans conséquence : rm -rf sur le parent
# emporte l'enfant, et un dossier préexistant n'entre jamais dans la liste.
#
# ${arr[@]+"${arr[@]}"} plutôt que "${arr[@]}" : sous bash < 4.4 (macOS
# système, resté en 3.2 pour des raisons de licence), itérer un tableau
# vide avec set -u lève "unbound variable" - une erreur déclenchée dans le
# rollback lui-même, au pire moment possible.
# ----------------------------------------------------------------------------
rollback() {
  echo ""
  echo "❌ Échec ligne ${1:-?} : ${2:-commande inconnue}"
  echo "   rollback en cours..."

  for entry in ${ADDED_GITIGNORE_ENTRIES[@]+"${ADDED_GITIGNORE_ENTRIES[@]}"}; do
    remove_gitignore_entry "$entry"
    echo "   .gitignore - $entry retiré"
  done

  for f in ${CREATED_FILES[@]+"${CREATED_FILES[@]}"}; do
    rm -f "$f" && echo "   supprimé : $f"
  done

  for (( i=${#CREATED_DIRS[@]}-1; i>=0; i-- )); do
    rm -rf "${CREATED_DIRS[$i]}" && echo "   supprimé : ${CREATED_DIRS[$i]}"
  done

  if [ "$GIT_INITIALIZED" = true ]; then
    rm -rf ./.git && echo "   supprimé : .git"
  fi

  echo "↩️  Projet dans l'état initial."
  exit 1
}

trap 'rollback $LINENO "$BASH_COMMAND"' ERR

# ----------------------------------------------------------------------------
# Options
#   --mobile   → checklist OWASP Mobile Top 10 au lieu du Top 10 web
#   --no-docs  → ne génère pas docs/ (projet de design pur, POC jetable)
# ----------------------------------------------------------------------------
MOBILE=false
WITH_DOCS=true

for arg in "$@"; do
  case "$arg" in
    --mobile)  MOBILE=true ;;
    --no-docs) WITH_DOCS=false ;;
    *)
      echo "⚠️  Option inconnue : $arg"
      echo "    Options valides : --mobile, --no-docs"
      exit 1
      ;;
  esac
done

# --mobile ne pilote qu'une chose : la variante de docs/security/owasp.md.
# Sans docs/, il n'a aucun effet. On le signale plutôt que de l'ignorer en
# silence - mais on ne refuse pas : la combinaison est inoffensive, et la
# faire échouer gênerait un alias ou un script appelant.
if [ "$MOBILE" = true ] && [ "$WITH_DOCS" = false ]; then
  echo "⚠️  --mobile ignoré : sans docs/, il n'y a pas de checklist OWASP à choisir."
fi

# ----------------------------------------------------------------------------
# Garde-fou : ne jamais s'exécuter depuis le home ou la racine
# Le script écrit et git init dans le dossier courant - une erreur de
# navigation aurait des conséquences étendues.
# ----------------------------------------------------------------------------
if [ "$PWD" = "$HOME" ] || [ "$PWD" = "/" ]; then
  echo "⚠️  Ne pas lancer depuis ~ ou / - navigue d'abord dans ton projet."
  exit 1
fi

PROJECT_NAME=$(basename "$PWD")
TODAY=$(date +%Y-%m-%d)

echo "🚀 Init - $PROJECT_NAME..."

# ----------------------------------------------------------------------------
# Dossiers
# DESIGN_CREATED distingue « j'ai créé ./design » de « il existait déjà » :
# sans ça, le rollback supprimerait un dossier design/ préexistant avec tout
# son contenu. Le parent est empilé après ses enfants pour être supprimé en
# dernier (la boucle du rollback dépile à l'envers).
# ----------------------------------------------------------------------------
DESIGN_CREATED=false
if [ ! -d "./design" ]; then
  DESIGN_CREATED=true
fi

for dir in "./design/maquettes" "./.claude" "./brief"; do
  if [ ! -d "$dir" ]; then
    mkdir -p "$dir"
    CREATED_DIRS+=("$dir")
  fi
done

if [ "$DESIGN_CREATED" = true ]; then
  CREATED_DIRS+=("./design")
fi

# Même logique pour docs/ : on ne note le parent que si c'est nous qui l'avons
# créé, pour ne jamais supprimer un docs/ préexistant au rollback.
if [ "$WITH_DOCS" = true ]; then
  DOCS_CREATED=false
  if [ ! -d "./docs" ]; then
    DOCS_CREATED=true
  fi

  for dir in "./docs/security" "./docs/adr"; do
    if [ ! -d "$dir" ]; then
      mkdir -p "$dir"
      CREATED_DIRS+=("$dir")
    fi
  done

  if [ "$DOCS_CREATED" = true ]; then
    CREATED_DIRS+=("./docs")
  fi
fi

# ----------------------------------------------------------------------------
# design/contexte.md - design system lu par l'agent Alexis
# Porte les valeurs ET les intentions d'usage : c'est ce que la config CSS
# du projet ne dit pas, quelle qu'elle soit. Alexis le met à jour quand une
# maquette introduit une valeur absente (règle dans le CLAUDE.md global).
# ----------------------------------------------------------------------------
if [ ! -f ./design/contexte.md ]; then
  cat > ./design/contexte.md << EOF
# Contexte Design - $PROJECT_NAME

## Design System
- Couleurs :
- Typographie :
- Spacing :
- Border radius :
- Ombres :

## Écrans produits
- Aucun pour l'instant

## Prochain écran prévu
-
EOF
  CREATED_FILES+=("./design/contexte.md")
  echo "   ./design/contexte.md - créé"
else
  echo "   ./design/contexte.md - déjà présent, conservé"
fi

# ----------------------------------------------------------------------------
# design/maquettes/.gitkeep - fait exister le dossier dans le dépôt
# Git ne versionne pas les dossiers vides : sans ce fichier, design/maquettes/
# est absent du commit initial et n'existe pas après un clone, alors que le
# message de fin annonce un dossier commité.
# ----------------------------------------------------------------------------
if [ ! -f ./design/maquettes/.gitkeep ]; then
  : > ./design/maquettes/.gitkeep
  CREATED_FILES+=("./design/maquettes/.gitkeep")
  echo "   ./design/maquettes/.gitkeep - créé"
fi

# ============================================================================
# docs/ - les trois outils de cadrage
#
#   architecture.md    → les cinq piliers. Se remplit au jour zéro, si possible
#                        avec le client. Se relit en fin de phase.
#   security/owasp.md  → se remplit feature par feature, jamais au kickoff.
#   adr/               → un fichier par décision, au moment où on tranche.
#
# Les règles de mise à jour vivent dans ~/.claude/CLAUDE.md, conditionnées à
# l'existence de chaque fichier.
# ============================================================================
if [ "$WITH_DOCS" = true ]; then

# ----------------------------------------------------------------------------
# docs/README.md - index : dit quel fichier ouvrir et quand
# ----------------------------------------------------------------------------
if [ ! -f ./docs/README.md ]; then
  cat > ./docs/README.md << EOF
# Documentation - $PROJECT_NAME

| Fichier | Quand l'ouvrir |
|---|---|
| \`architecture.md\` | Au démarrage, puis à chaque fin de phase |
| \`security/owasp.md\` | À chaque feature touchant auth / données / entrées |
| \`adr/\` | À chaque décision technique structurante |

Créé le $TODAY
EOF
  CREATED_FILES+=("./docs/README.md")
  echo "   ./docs/README.md - créé"
else
  echo "   ./docs/README.md - déjà présent, conservé"
fi

# ----------------------------------------------------------------------------
# docs/architecture.md - les cinq piliers, posés en questions
#
# Les titres seuls ne font pas réfléchir : ce sont les questions qui forcent
# une réponse. « Ce qu'on ne fait pas » est la ligne la plus utile - c'est
# elle qui protège quand on demande six mois plus tard pourquoi ça ne tient
# pas la charge.
# ----------------------------------------------------------------------------
if [ ! -f ./docs/architecture.md ]; then
  cat > ./docs/architecture.md << EOF
# Architecture - les cinq piliers

Créé le $TODAY · Dernière revue : -

> Une réponse par pilier. « Non applicable » et « à décider » sont des
> réponses valides - mais elles doivent être écrites.

---

## 1. Fiabilité

*Combien de temps l'appli a-t-elle le droit d'être indisponible ?
Que se passe-t-il quand une dépendance externe tombe ?
Comment on restaure, et depuis quoi ?*

- **Exigence** (chiffrée) :
- **Comment on y répond** (mécanisme + où dans le code) :
- **Ce qu'on ne fait pas** :

---

## 2. Sécurité

*Qui a le droit de faire quoi ? Où sont les données sensibles ?
Quelles contraintes réglementaires s'appliquent ?*

- **Exigence** :
- **Comment on y répond** :
- **Ce qu'on ne fait pas** :

> Détail des dix points de référence : voir \`security/owasp.md\`.

---

## 3. Excellence opérationnelle

*Comment je saurai que ça casse en prod, et en combien de temps ?
Comment on déploie, et comment on revient en arrière ?
Qui reprend ce code dans six mois, et qu'est-ce qui va le bloquer ?*

- **Exigence** :
- **Comment on y répond** :
- **Ce qu'on ne fait pas** :

---

## 4. Efficacité des performances

*Combien d'utilisateurs et de données au lancement ? Dans un an ?
Quel temps de réponse acceptable, et sur quel parcours ?
Qu'est-ce qui casse en premier quand ça monte ?*

- **Exigence** :
- **Comment on y répond** :
- **Ce qu'on ne fait pas** :

---

## 5. Optimisation des coûts

*Combien ça coûte par mois ? Qu'est-ce qui fait exploser la facture ?
Quel est le budget, et qui le valide ?*

- **Exigence** :
- **Comment on y répond** :
- **Ce qu'on ne fait pas** :
EOF
  CREATED_FILES+=("./docs/architecture.md")
  echo "   ./docs/architecture.md - créé"
else
  echo "   ./docs/architecture.md - déjà présent, conservé"
fi

# ----------------------------------------------------------------------------
# docs/security/owasp.md - variante web ou mobile selon --mobile
#
# La colonne « Où c'est traité » est celle qui a de la valeur : une case
# cochée sans référence au code réel est décorative et ne passe aucun audit.
# ----------------------------------------------------------------------------
if [ ! -f ./docs/security/owasp.md ]; then
  if [ "$MOBILE" = false ]; then
    cat > ./docs/security/owasp.md << EOF
# Sécurité - OWASP Top 10:2025

Créé le $TODAY · Dernière revue : -

> Se remplit **feature par feature**, pas au démarrage.
> États : \`fait\` · \`non applicable\` · \`à faire\`
> ⚠️ Vérifier la version en cours sur
> https://owasp.org/Top10/ avant tout usage en livrable.

| # | Point | État | Où c'est traité |
|---|---|---|---|
| A01 | Broken Access Control (inclut SSRF) | à faire | |
| A02 | Security Misconfiguration | à faire | |
| A03 | Software Supply Chain Failures | à faire | |
| A04 | Cryptographic Failures | à faire | |
| A05 | Injection | à faire | |
| A06 | Insecure Design | à faire | |
| A07 | Authentication Failures | à faire | |
| A08 | Software or Data Integrity Failures | à faire | |
| A09 | Security Logging & Alerting Failures | à faire | |
| A10 | Mishandling of Exceptional Conditions | à faire | |

---

## Notes

<!-- Exceptions assumées, points à revoir avant prod -->
EOF
  else
    cat > ./docs/security/owasp.md << EOF
# Sécurité - OWASP Mobile Top 10

Créé le $TODAY · Dernière revue : -

> Se remplit **feature par feature**, pas au démarrage.
> États : \`fait\` · \`non applicable\` · \`à faire\`
> ⚠️ Vérifier la version en cours sur
> https://owasp.org/www-project-mobile-top-10/ avant tout usage en livrable.

| # | Point | État | Où c'est traité |
|---|---|---|---|
| M1 | Usage impropre des identifiants | à faire | |
| M2 | Sécurité insuffisante de la chaîne d'approvisionnement | à faire | |
| M3 | Authentification / autorisation non sécurisées | à faire | |
| M4 | Validation d'entrée/sortie insuffisante | à faire | |
| M5 | Communication non sécurisée | à faire | |
| M6 | Contrôles de confidentialité insuffisants | à faire | |
| M7 | Protection insuffisante du binaire | à faire | |
| M8 | Mauvaise configuration de sécurité | à faire | |
| M9 | Stockage de données non sécurisé | à faire | |
| M10 | Cryptographie insuffisante | à faire | |

---

## Notes

<!-- Exceptions assumées, points à revoir avant publication -->
EOF
  fi
  CREATED_FILES+=("./docs/security/owasp.md")
  echo "   ./docs/security/owasp.md - créé$([ "$MOBILE" = true ] && echo " (mobile)")"
else
  echo "   ./docs/security/owasp.md - déjà présent, conservé"
fi

# ----------------------------------------------------------------------------
# docs/adr/0000-template.md - modèle à copier
# Quoté (<< 'EOF') : le contenu ne doit subir aucune substitution.
# ----------------------------------------------------------------------------
if [ ! -f ./docs/adr/0000-template.md ]; then
  cat > ./docs/adr/0000-template.md << 'EOF'
# NNNN - Titre de la décision

- **Statut** : Proposé | Accepté | Remplacé par NNNN
- **Date** : AAAA-MM-JJ

## Contexte

Quel problème se pose, et dans quelles contraintes. Les faits, pas la solution.

## Décision

Ce qu'on fait. Une phrase à l'indicatif : « On utilise X. »

## Alternatives écartées

Ce qu'on a envisagé et pourquoi non. C'est la section qui a le plus de valeur
dans six mois.

## Conséquences

Ce que ça implique, y compris les inconvénients acceptés.
EOF
  CREATED_FILES+=("./docs/adr/0000-template.md")
  echo "   ./docs/adr/0000-template.md - créé"
else
  echo "   ./docs/adr/0000-template.md - déjà présent, conservé"
fi

# ----------------------------------------------------------------------------
# docs/adr/0001 - amorce le dossier et sert d'exemple du format
# ----------------------------------------------------------------------------
if [ ! -f ./docs/adr/0001-utiliser-les-adr.md ]; then
  cat > ./docs/adr/0001-utiliser-les-adr.md << EOF
# 0001 - Tracer les décisions techniques dans des ADR

- **Statut** : Accepté
- **Date** : $TODAY

## Contexte

Les décisions techniques structurantes se prennent en cours de projet et se
perdent. Six mois plus tard, personne - y compris soi-même - ne sait pourquoi
telle option a été retenue plutôt qu'une autre, ni ce qui avait été écarté.

## Décision

Chaque décision technique structurante donne lieu à un fichier dans
\`docs/adr/\`, nommé \`NNNN-titre-en-kebab-case.md\`, sur le modèle de
\`0000-template.md\`.

## Alternatives écartées

- **Un fichier unique** - plus simple à parcourir, mais écrase l'historique
  git, ne donne pas de référence stable citable, et devient illisible en
  croissant. Compensé ici par le tableau récapitulatif du README.
- **Ne rien tracer** - repose sur la mémoire, ne survit pas à un changement
  d'équipe.

## Conséquences

- La numérotation ne recule jamais : on ne renumérote pas, on ne supprime pas.
- Un ADR n'est pas modifié. Quand la décision change, on en écrit un nouveau
  et l'ancien passe en « Remplacé par NNNN ».
- Le tableau de \`README.md\` est mis à jour à chaque ajout.
EOF
  CREATED_FILES+=("./docs/adr/0001-utiliser-les-adr.md")
  echo "   ./docs/adr/0001-utiliser-les-adr.md - créé"
else
  echo "   ./docs/adr/0001-utiliser-les-adr.md - déjà présent, conservé"
fi

# ----------------------------------------------------------------------------
# docs/adr/README.md - vue d'ensemble
# Répond au confort du fichier unique (tout voir d'un coup d'œil) sans en
# payer les coûts : un fichier par décision, un index pour les parcourir.
# ----------------------------------------------------------------------------
if [ ! -f ./docs/adr/README.md ]; then
  cat > ./docs/adr/README.md << EOF
# Décisions d'architecture (ADR)

Une décision = un fichier. Voir \`0000-template.md\` pour le format.

| # | Titre | Statut | Date |
|---|---|---|---|
| [0001](0001-utiliser-les-adr.md) | Tracer les décisions techniques dans des ADR | Accepté | $TODAY |
EOF
  CREATED_FILES+=("./docs/adr/README.md")
  echo "   ./docs/adr/README.md - créé"
else
  echo "   ./docs/adr/README.md - déjà présent, conservé"
fi

# ----------------------------------------------------------------------------
# CHANGELOG.md - historique des versions, format Keep a Changelog + SemVer
#
# Différent de git log : celui-ci est écrit pour un lecteur qui ne va pas
# dérouler l'historique commit par commit - un jury de certification, un
# client. Une entrée par version ou par étape significative, pas par commit.
# Racine du projet, pas docs/ : c'est la convention Keep a Changelog, et
# GitHub/GitLab l'affichent automatiquement à cet emplacement.
# ----------------------------------------------------------------------------
if [ ! -f ./CHANGELOG.md ]; then
  cat > ./CHANGELOG.md << EOF
# Changelog

Toutes les modifications notables de ce projet sont documentées ici.

Format basé sur [Keep a Changelog](https://keepachangelog.com/fr/1.1.0/),
versionnage selon [Semantic Versioning](https://semver.org/lang/fr/).

## [Non publié]

### Ajouté
- Structure initiale du projet ($TODAY)
EOF
  CREATED_FILES+=("./CHANGELOG.md")
  echo "   ./CHANGELOG.md - créé"
else
  echo "   ./CHANGELOG.md - déjà présent, conservé"
fi

fi  # fin WITH_DOCS

# ----------------------------------------------------------------------------
# brief/ - documents fournis par le client, jamais versionnés
#
# Cahier des charges, specs, maquettes reçues, comptes rendus de réunion,
# exports de l'existant. Ce sont des documents qui ne t'appartiennent pas :
# ils restent sur ta machine et n'entrent pas dans un dépôt que le client
# ou un tiers pourrait cloner.
#
# Le README ci-dessous est un pense-bête local, lui aussi non versionné.
# ----------------------------------------------------------------------------
if [ ! -f ./brief/README.md ]; then
  cat > ./brief/README.md << EOF
# Brief - $PROJECT_NAME

Documents fournis par le client. **Non versionné**, ne quitte pas cette machine.

- Cahier des charges, spécifications
- Maquettes et chartes reçues
- Comptes rendus de réunion, échanges de cadrage
- Accès et exports de l'existant (hors identifiants)

Ce qui est produit à partir de ces documents va dans \`docs/\`, qui lui est
versionné.

> Pas de secrets ici : identifiants, clés d'API et accès serveur passent par
> un gestionnaire de mots de passe, pas par un fichier.
>
> Ce dossier n'est pas sauvegardé par git. Prévoir une copie ailleurs.

Créé le $TODAY
EOF
  CREATED_FILES+=("./brief/README.md")
  echo "   ./brief/README.md - créé"
else
  echo "   ./brief/README.md - déjà présent, conservé"
fi

# ----------------------------------------------------------------------------
# .gitattributes - fins de ligne normalisées en LF
# Évite les diffs entiers en CRLF/LF entre Windows et les runners CI.
# ----------------------------------------------------------------------------
if [ ! -f ./.gitattributes ]; then
  echo '* text=auto eol=lf' > ./.gitattributes
  CREATED_FILES+=("./.gitattributes")
  echo "   .gitattributes - créé (eol=lf)"
fi

# ----------------------------------------------------------------------------
# .gitignore
#
# Ne sont ignorés que les fichiers personnels ou qui ne t'appartiennent pas :
#   - brief/                      -> documents client, ne quittent pas la machine
#   - .claude/settings.local.json -> permissions perso, écrit par Claude Code
#   - .graft/                     -> cache d'index de Graft, reconstructible
#
# Volontairement PAS ignorés :
#   - design/maquettes/  → sorties d'Alexis, non reproductibles à l'identique,
#                          donc des sources : elles se versionnent
#   - .claude/           → skills, agents et settings.json partagés du projet
#
# grep -qxF : comparaison en ligne entière et littérale. Sans le -x,
# ".claude/settings.local.json" serait vu comme déjà présent dès qu'une
# ligne ".claude/" existe.
# ----------------------------------------------------------------------------
if [ ! -f ./.gitignore ]; then
  touch ./.gitignore
  CREATED_FILES+=("./.gitignore")
fi

for entry in "brief/" ".claude/settings.local.json" ".graft/"; do
  if ! grep -qxF "$entry" ./.gitignore; then
    echo "$entry" >> ./.gitignore
    ADDED_GITIGNORE_ENTRIES+=("$entry")
    echo "   .gitignore - $entry ajouté"
  fi
done

# ----------------------------------------------------------------------------
# .claude/settings.json - config Claude Code partagée du projet
# Fichier commité : permissions, hooks. Les secrets n'y ont pas leur place,
# et les serveurs MCP vont dans .mcp.json à la racine.
# ----------------------------------------------------------------------------
if [ ! -f ./.claude/settings.json ]; then
  echo '{}' > ./.claude/settings.json
  CREATED_FILES+=("./.claude/settings.json")
fi

echo ""
echo "✅ Structure prête :"
echo "   .gitattributes       - fins de ligne LF (commité)"
echo "   ./design/contexte.md - design system Alexis (commité)"
echo "   ./design/maquettes/  - maquettes HTML (commitées)"
echo "   ./brief/             - documents client (ignorés par git)"
echo "   ./.claude/           - config, skills et agents (commité)"
echo "   ./.claude/settings.local.json - perso (ignoré par git)"
echo "   ./.graft/            - cache d'index Graft (ignoré par git)"
if [ "$WITH_DOCS" = true ]; then
  echo "   ./docs/architecture.md   - les cinq piliers, à remplir au démarrage"
  echo "   ./docs/security/owasp.md - checklist, à remplir feature par feature"
  echo "   ./docs/adr/              - une décision = un fichier"
  echo "   ./CHANGELOG.md           - une entrée par PR, avant validation"
fi
echo ""

# ----------------------------------------------------------------------------
# Init git
# Le commit initial n'a lieu que si le dépôt vient d'être créé par ce script.
# Sur un dépôt existant, on ne touche à rien : l'historique appartient au projet.
# ----------------------------------------------------------------------------
if ! command -v git &> /dev/null; then
  echo "⚠️  git non trouvé - init ignoré"
else
  if [ ! -d ./.git ]; then
    git init

    # Ajout ciblé : seuls les fichiers créés par ce script entrent dans le
    # commit initial. Un `git add .` embarquerait tout ce qui traînait déjà
    # dans le dossier - brouillons, fichiers d'un autre outil, secrets.
    # Le .gitignore s'y ajoute s'il a été modifié sans avoir été créé (cas
    # d'un fichier préexistant dans un dossier sans dépôt).
    TO_ADD=(${CREATED_FILES[@]+"${CREATED_FILES[@]}"})
    if [ "${#ADDED_GITIGNORE_ENTRIES[@]}" -gt 0 ] && [ -f ./.gitignore ]; then
      TO_ADD+=("./.gitignore")
    fi

    # Un .gitignore préexistant peut couvrir un fichier qu'on vient de créer
    # (ex. une ligne `.claude/`). `git add` sur un chemin ignoré échoue -
    # là où `git add .` les ignorait en silence. On les écarte donc plutôt
    # que de les forcer : la règle de l'utilisateur prime.
    TO_COMMIT=()
    for f in ${TO_ADD[@]+"${TO_ADD[@]}"}; do
      git check-ignore -q "$f" || TO_COMMIT+=("$f")
    done

    GIT_INITIALIZED=true

    if [ "${#TO_COMMIT[@]}" -gt 0 ]; then
      git add "${TO_COMMIT[@]}"
      git commit -m "init: structure projet - $PROJECT_NAME"
      echo "   git - repo initialisé ($(git ls-files | wc -l | tr -d ' ') fichiers commités)"
      RESTANTS=$(git status --porcelain --untracked-files=normal | grep -c '^??' || true)
      if [ "$RESTANTS" -gt 0 ]; then
        echo "   git - $RESTANTS élément(s) non suivi(s) laissé(s) de côté (git status)"
      fi
    else
      echo "   git - repo initialisé, rien de neuf à commiter"
    fi
  else
    echo "   git - repo déjà existant, rien à faire"
  fi
fi

echo ""
echo "✅ Projet prêt."
echo "💡 Pense à /init une fois la stack en place pour générer le CLAUDE.md."
