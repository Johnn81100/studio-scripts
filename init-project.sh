#!/usr/bin/env bash
set -Eeuo pipefail
# ============================================================================
# init-project.sh - Structure de base d'un nouveau projet
# Usage : init-project [--mobile] [--no-docs] [--gitlab]  (racine du projet)
#
# Crée : design/ (contexte + maquettes), docs/ (piliers, OWASP, ADR),
#        .claude/, .gitattributes, .gitignore, puis initialise git.
#
# Idempotent : relançable sans risque, tout fichier déjà présent est conservé.
# Transactionnel : la moindre erreur déclenche un rollback complet.
# ============================================================================

# ----------------------------------------------------------------------------
# Version
#
# Elle parle de ce qui est GÉNÉRÉ, pas du code du script. Un refactor interne
# qui laisse la sortie inchangée ne la bouge pas ; un modèle modifié la fait
# passer en mineure ; un fichier généré renommé ou supprimé, en majeure.
#
# Inscrite dans le message du commit initial des projets créés : aucun fichier
# en plus, et n'importe quel projet peut dire avec quelle version il est né.
# ----------------------------------------------------------------------------
VERSION="3.1.0"

# ----------------------------------------------------------------------------
# Où vit le script - et donc où vivent ses modèles
#
# BASH_SOURCE[0] contient le chemin d'appel, pas la cible : lancé via un lien
# symbolique, dirname renverrait le dossier du lien, où templates/ n'existe
# pas. La boucle suit les liens un par un - y compris en chaîne, et en
# rattachant un lien relatif au dossier qui le contient.
#
# readlink nu, jamais readlink -f : l'option est une extension GNU, absente
# des macOS anciens. Même famille de piège que sed -i, déjà bannie d'ici.
# ----------------------------------------------------------------------------
src="${BASH_SOURCE[0]}"
while [ -L "$src" ]; do
  dir=$(cd -P "$(dirname "$src")" && pwd)
  src=$(readlink "$src")
  case "$src" in /*) ;; *) src="$dir/$src" ;; esac
done
SCRIPT_DIR=$(cd -P "$(dirname "$src")" && pwd)
TEMPLATES="$SCRIPT_DIR/templates"

# ----------------------------------------------------------------------------
# rendre MODÈLE DESTINATION - copie un modèle en substituant ses marqueurs
#
# Substitution littérale via index/substr, et non gsub : dans un remplacement
# awk, & désigne le motif trouvé. Un projet nommé « client & co » corromprait
# la sortie - et la suite teste déjà les noms avec espaces, accents et
# apostrophe.
#
# Les modèles sans marqueur passent ici sans dommage. Le ${{ }} des workflows
# GitHub n'est pas touché : seuls {{PROJET}} et {{DATE}} sont reconnus.
#
# Un troisième argument, facultatif, retire les lignes qui contiennent cette
# chaîne, comparée en littéral : la case design/contexte.md d'un template de
# PR n'a rien à faire dans un projet sans design/.
# ----------------------------------------------------------------------------
rendre() {
  # En simulation, rendre() ne rend rien : c'est le point de passage unique
  # des seize fichiers issus d'un modèle. Le message du site appelant est
  # imprimé quand même - il dit ce qui serait écrit.
  if [ "$SIMULER" = true ]; then return 0; fi
  awk -v projet="$PROJECT_NAME" -v jour="$TODAY" -v sans="${3:-}" '
    sans != "" && index($0, sans) > 0 { next }
    function remplacer(l, cible, valeur,   i, o) {
      o = ""
      while ((i = index(l, cible)) > 0) {
        o = o substr(l, 1, i - 1) valeur
        l = substr(l, i + length(cible))
      }
      return o l
    }
    {
      l = remplacer($0, "{{PROJET}}", projet)
      l = remplacer(l, "{{DATE}}", jour)
      print l
    }
  ' "$1" > "$2"
}

# ----------------------------------------------------------------------------
# État du rollback
# Chaque création est enregistrée ici au fur et à mesure. En cas d'erreur,
# rollback() se sert de ces listes pour défaire exactement ce qui a été fait -
# et rien d'autre. Un fichier déjà présent avant le lancement n'y entre jamais.
# ----------------------------------------------------------------------------
CREATED_FILES=()
CREATED_DIRS=()
ADDED_GITIGNORE_ENTRIES=()
SNAPSHOTS=()
GIT_INITIALIZED=false

# ----------------------------------------------------------------------------
# remove_entry - retire une ligne d'un fichier de config git
#
# Comparaison en ligne entière et en littéral (-x -F) : les points et les
# slashes du chemin ne sont pas interprétés comme du regex, et une entrée
# voisine qui contiendrait la même sous-chaîne n'est pas touchée.
# Le `|| true` couvre le cas où le .gitignore se retrouve vide : grep -v sort
# en code 1 quand il n'affiche rien, ce qui ferait échouer le rollback sous
# `set -e`.
# ----------------------------------------------------------------------------
remove_entry() {
  local file="$1" entry="$2"
  [ -f "$file" ] || return 0
  local tmp
  tmp=$(mktemp)
  grep -vxF "$entry" "$file" > "$tmp" || true
  mv "$tmp" "$file"
}

# ----------------------------------------------------------------------------
# snapshot - photographie un fichier préexistant avant de le modifier
#
# Le rollback sait supprimer un fichier qu'il a créé et retirer une ligne
# qu'il a ajoutée, mais pas défaire une modification dans un fichier qui
# existait avant lui. Sans cette copie, un échec survenant après l'ajout
# d'une section OWASP laisserait le fichier à demi modifié - alors que le
# script annonce « projet dans l'état initial ».
#
# Une seule photo par fichier : la première, donc l'état d'avant tout.
# Séparateur `|` plutôt qu'une tabulation, invisible et fragile à relire ;
# aucun chemin généré ici n'en contient.
# ----------------------------------------------------------------------------
snapshot() {
  local f="$1" s copie
  for s in ${SNAPSHOTS[@]+"${SNAPSHOTS[@]}"}; do
    if [ "${s%%|*}" = "$f" ]; then
      return 0
    fi
  done
  copie=$(mktemp)
  cp "$f" "$copie"
  SNAPSHOTS+=("$f|$copie")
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
    remove_entry ./.gitignore "$entry"
    echo "   .gitignore - $entry retiré"
  done

  for s in ${SNAPSHOTS[@]+"${SNAPSHOTS[@]}"}; do
    cp "${s#*|}" "${s%%|*}"
    echo "   restauré : ${s%%|*}"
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
# ----------------------------------------------------------------------------
# Options - aucune n'a de valeur par défaut
#   --web / --mobile    → référentiel(s) OWASP, cumulables
#   --github / --gitlab → forge, cumulables
#   --no-docs           → ne génère pas docs/ (design pur, POC jetable)
#   --no-design         → ne génère pas design/ (projet sans interface)
#
# Un défaut décidait à ta place d'un choix structurant : la forge et le
# référentiel se découvraient six mois plus tard, dans un .github/ orphelin
# au milieu d'un projet GitLab. La commande voulait dire deux choses selon le
# dossier où on la tapait - la classe de bug qu'on veut supprimer, pas gérer.
#
# Le refus n'est pas une rigueur de principe : ce script se lance une dizaine
# de fois par an. À cette fréquence on ne se souvient plus des options, et le
# message de refus est la seule documentation qu'on lira. Deux flags à taper
# ne sont pas de la friction ; un .github/ à supprimer six mois plus tard, si.
#
# --no-docs échappe à la règle. C'est une soustraction, pas un choix entre
# deux branches équivalentes : les docs sont la raison d'être du script, pas
# une variante à réclamer à chaque appel. La règle générale, valable pour les
# options futures - obligatoire quand les branches sont équivalentes, défaut
# quand l'une est la raison d'être de l'outil.
# ----------------------------------------------------------------------------
SIMULER=false
WEB=false
MOBILE=false
WITH_DOCS=true
WITH_DESIGN=true
GITHUB=false
GITLAB=false

for arg in "$@"; do
  case "$arg" in
    --web)     WEB=true ;;
    --mobile)  MOBILE=true ;;
    --no-docs) WITH_DOCS=false ;;
    --no-design) WITH_DESIGN=false ;;
    --github)  GITHUB=true ;;
    --gitlab)  GITLAB=true ;;
    --simuler) SIMULER=true ;;
    *)
      echo "⚠️  Option inconnue : $arg"
      echo "    Options valides : --web, --mobile, --github, --gitlab, --no-docs, --no-design, --simuler"
      exit 1
      ;;
  esac
done

# Les verbes de la sortie. Une simulation qui annonce « créé » ment sur ce
# qu elle vient de faire : les messages sont les mêmes, le temps change.
CREE="créé"; AJOUTE="ajouté"; AJOUTEE="ajoutée"
if [ "$SIMULER" = true ]; then
  CREE="serait créé"; AJOUTE="serait ajouté"; AJOUTEE="serait ajoutée"
fi

# Sans design/, la case qui le rappelle quitte les templates de PR et de MR.
CASE_DESIGN=""
if [ "$WITH_DESIGN" = false ]; then CASE_DESIGN="design/contexte.md"; fi


# ----------------------------------------------------------------------------
# Garde-fou : ne jamais s'exécuter depuis le home ou la racine
# Le script écrit et git init dans le dossier courant - une erreur de
# navigation aurait des conséquences étendues.
# ----------------------------------------------------------------------------
if [ "$PWD" = "$HOME" ] || [ "$PWD" = "/" ]; then
  echo "⚠️  Ne pas lancer depuis ~ ou / - navigue d'abord dans ton projet."
  exit 1
fi

# ----------------------------------------------------------------------------
# Second garde-fou : les modèles doivent être là
#
# Placé ici, avec le précédent et AVANT la moindre création : découvrir des
# modèles manquants après avoir écrit trois fichiers reviendrait à déclencher
# un rollback pour une erreur d'installation, pas d'exécution.
# ----------------------------------------------------------------------------
if [ ! -d "$TEMPLATES" ]; then
  echo "⚠️  Modèles introuvables : $TEMPLATES"
  echo "    Le script lit ses modèles dans templates/, à côté de lui."
  echo "    Il doit rester dans son dépôt - un fichier copié seul ne suffit plus."
  exit 1
fi

# ----------------------------------------------------------------------------
# ----------------------------------------------------------------------------
# ----------------------------------------------------------------------------
# Les signaux d'un projet déjà échafaudé
#
# Source unique : le refus les lit pour suggérer les flags d'origine, et
# l'avertissement de contradiction pour repérer une forge qui jure avec le
# disque. Deux copies de cette liste divergeraient un jour.
#
# Le repère est toujours un fichier que CE script génère, jamais un dossier :
# un .github/ existe dans quantité de dépôts pour dependabot ou CODEOWNERS, et
# le prendre pour un signal ferait crier au faux positif sur un projet GitLab
# parfaitement sain.
#
# L'OWASP se lit par la première colonne du tableau, `| A01 ` et `| M1 ` : la
# seule chose qui ne bouge jamais dans ce fichier, les autres colonnes étant
# remplies à la main.
# ----------------------------------------------------------------------------
a_du_gitlab() { [ -f ./.gitlab-ci.yml ] || [ -f ./.gitlab/merge_request_templates/Default.md ]; }
a_du_github() { [ -f ./.github/workflows/changelog.yml ] || [ -f ./.github/pull_request_template.md ]; }
a_owasp_web()    { [ -f ./docs/security/owasp.md ] && grep -q '^| A01 ' ./docs/security/owasp.md; }
a_owasp_mobile() { [ -f ./docs/security/owasp.md ] && grep -q '^| M1 '  ./docs/security/owasp.md; }
a_ete_echafaude() { a_owasp_web || a_owasp_mobile || a_du_github || a_du_gitlab; }

# Un projet déjà échafaudé sans design/ l'a retiré : le script crée toujours
# design/ hors --no-design. Sans échafaudage reconnu, l'absence ne dit rien -
# un projet en cours n'en a simplement jamais eu.
design_retire() { [ ! -d ./design ] && a_ete_echafaude; }

# ----------------------------------------------------------------------------
# Les choix obligatoires
#
# Placé APRÈS les garde-fous : un script copié seul, ou lancé depuis ~, a un
# problème d'installation, pas d'options. Lui réclamer --web l'enverrait
# corriger la mauvaise chose.
#
# Les deux manques sont réclamés ensemble, jamais l'un après l'autre : deux
# refus successifs feraient relancer la commande deux fois pour la même
# raison.
# ----------------------------------------------------------------------------
OWASP_MANQUANT=false
FORGE_MANQUANTE=false
if [ "$WEB" = false ] && [ "$MOBILE" = false ]; then OWASP_MANQUANT=true; fi
if [ "$GITHUB" = false ] && [ "$GITLAB" = false ]; then FORGE_MANQUANTE=true; fi

if [ "$WITH_DOCS" = true ] && { [ "$OWASP_MANQUANT" = true ] || [ "$FORGE_MANQUANTE" = true ]; }; then
  echo "⚠️  Il manque un choix, et le script ne le fait pas à ta place."
  echo ""

  # Un projet déjà échafaudé porte la réponse sur son disque. Ne pas la lire
  # reviendrait à faire deviner à l'utilisateur ce que le script sait déjà -
  # et six mois après la création, personne ne se souvient des flags tapés.
  RECONNU=false
  if a_ete_echafaude; then RECONNU=true; fi

  if [ "$RECONNU" = true ]; then
    echo "   Ce projet porte déjà :"
    if a_owasp_web;    then echo "      docs/security/owasp.md, section Web      → --web"; fi
    if a_owasp_mobile; then echo "      docs/security/owasp.md, section Mobile   → --mobile"; fi
    if a_du_github;    then echo "      .github/ (template PR, job Actions)      → --github"; fi
    if a_du_gitlab;    then echo "      .gitlab-ci.yml                           → --gitlab"; fi
    if design_retire;  then echo "      aucun design/                            → --no-design"; fi
    echo ""
  fi

  # La commande n'est suggérée que si les DEUX axes se lisent sur le disque :
  # en suggérer une incomplète la ferait refuser à son tour, ce qui serait
  # une façon coûteuse de ne rien dire.
  SUGGESTION=""
  if a_owasp_web;    then SUGGESTION="$SUGGESTION --web"; fi
  if a_owasp_mobile; then SUGGESTION="$SUGGESTION --mobile"; fi
  if a_du_github;    then SUGGESTION="$SUGGESTION --github"; fi
  if a_du_gitlab;    then SUGGESTION="$SUGGESTION --gitlab"; fi
  # Sans lui, la commande suggérée recréerait un dossier retiré exprès.
  if design_retire;  then SUGGESTION="$SUGGESTION --no-design"; fi

  COMPLETE=false
  if { a_owasp_web || a_owasp_mobile; } && { a_du_github || a_du_gitlab; }; then COMPLETE=true; fi

  if [ "$COMPLETE" = true ]; then
    # Projet reconnu : on remplace le catalogue par le rappel, on ne l'empile
    # pas dessus. Ici on ne choisit pas, on se souvient.
    echo "   La commande qui l'a créé était donc :"
    echo "      init-project$SUGGESTION"
    echo ""
    echo "   Ajoute --simuler pour voir ce qu'une relance changerait."
    exit 1
  fi

  # Projet neuf, ou moitié lisible : le catalogue, pour l'axe encore inconnu.
  if [ "$OWASP_MANQUANT" = true ] && ! a_owasp_web && ! a_owasp_mobile; then
    echo "   Référentiel OWASP   --web      le Top 10 web"
    echo "                       --mobile   le Mobile Top 10"
    echo "                       les deux   un monorepo qui porte les deux surfaces"
    echo ""
  fi
  if [ "$FORGE_MANQUANTE" = true ] && ! a_du_github && ! a_du_gitlab; then
    echo "   Forge               --github   template de PR + job Actions"
    echo "                       --gitlab   template de MR + job GitLab CI"
    echo ""
  fi
  echo "   init-project --web --github             le cas courant"
  echo "   init-project --mobile --gitlab"
  echo "   init-project --web --mobile --github    monorepo web + mobile"
  echo "   init-project --no-docs                  design pur : aucun des deux"
  echo ""
  echo "   Ces deux choix décident de fichiers commités dans le projet, et se"
  echo "   relancent à l'identique dans six mois : rien ici ne se devine."
  exit 1
fi

# Sans docs/, il n'y a ni checklist OWASP ni CHANGELOG à protéger : les flags
# passés quand même sont sans effet. On le signale plutôt que de les ignorer
# en silence - mais on ne refuse pas : la combinaison est inoffensive, et la
# faire échouer gênerait un alias ou un script appelant.
if [ "$WITH_DOCS" = false ]; then
  if [ "$WEB" = true ] || [ "$MOBILE" = true ]; then
    echo "⚠️  --web/--mobile sans effet : sans docs/, il n'y a pas de checklist OWASP."
  fi
  if [ "$GITHUB" = true ] || [ "$GITLAB" = true ]; then
    echo "⚠️  --github/--gitlab sans effet : sans docs/, il n'y a pas de CHANGELOG.md à protéger."
  fi
fi

# ----------------------------------------------------------------------------
# La forge demandée contredit-elle ce qui est déjà là ?
#
# On le dit, on ne décide rien : le flag explicite fait foi. L'obligation
# supprime l'oubli, pas la faute de frappe - un projet GitLab relancé avec
# --github par réflexe génère toujours les deux.
#
# Le repère, ce sont les fichiers que ce script génère, jamais le dossier :
# un .github/ existe dans quantité de dépôts pour dependabot ou CODEOWNERS,
# et le prendre pour un signal ferait crier au faux positif sur un projet
# GitLab parfaitement sain.
# ----------------------------------------------------------------------------
if [ "$GITHUB" = true ] && [ "$GITLAB" = false ]; then
  if a_du_gitlab; then
    echo "⚠️  --github demandé, mais ce projet porte déjà une config GitLab."
    echo "    Les deux vont cohabiter. Si c'est une faute de frappe, arrête ici."
  fi
fi
if [ "$GITLAB" = true ] && [ "$GITHUB" = false ]; then
  if a_du_github; then
    echo "⚠️  --gitlab demandé, mais ce projet porte déjà une config GitHub."
    echo "    Les deux vont cohabiter. Si c'est une faute de frappe, arrête ici."
  fi
fi

# Même logique pour design/ : une relance sans --no-design le recrée, alors
# que le projet l'avait peut-être retiré parce qu'il n'a pas d'interface. Le
# script obéit et le dit, en simulation comme en vrai.
if [ "$WITH_DESIGN" = true ] && design_retire; then
  echo "⚠️  design/ est absent d'un projet déjà échafaudé : la relance va le recréer."
  echo "    S'il a été retiré exprès, arrête ici et relance avec --no-design."
fi

# ----------------------------------------------------------------------------
# Le nom du projet
#
# Le dossier courant, sauf dans un worktree où il porte le nom de la branche :
# lancé depuis « sauverLaFace-DOCS-02 », le script inscrivait ce nom dans les
# quatre fichiers commités qui portent {{PROJET}} - AGENTS.md, docs/README.md,
# design/contexte.md, brief/README.md. Un artefact de branche, versionné.
#
# C'est la seconde moitié du bug du garde -d/-e : même situation, autre
# conséquence. Le garde corrigé empêche le commit parasite, pas cette
# déduction-là.
#
# Le test d'un worktree lié est --git-dir différent de --git-common-dir. Il
# faut comparer les chemins RÉSOLUS : depuis un simple sous-dossier de dépôt,
# git rend l'un en absolu et l'autre en relatif alors qu'ils désignent le même
# .git - une comparaison de chaînes prendrait apps/web pour un worktree et
# renommerait le projet là où il n'y a rien à corriger.
#
# Un sous-dossier reste donc traité comme avant : c'est un bug de worktree
# qu'on répare, pas une redéfinition de ce qu'est un projet.
# ----------------------------------------------------------------------------
PROJECT_NAME=$(basename "$PWD")
NOM_DEPUIS_DEPOT=false
if command -v git > /dev/null 2>&1 && git rev-parse --git-dir > /dev/null 2>&1; then
  gitdir=$(cd -P "$(git rev-parse --git-dir)" 2>/dev/null && pwd) || gitdir=""
  commun=$(cd -P "$(git rev-parse --git-common-dir)" 2>/dev/null && pwd) || commun=""
  if [ -n "$gitdir" ] && [ -n "$commun" ] && [ "$gitdir" != "$commun" ]; then
    racine=$(cd -P "$commun/.." 2>/dev/null && pwd) || racine=""
    if [ -n "$racine" ]; then
      PROJECT_NAME=$(basename "$racine")
      NOM_DEPUIS_DEPOT=true
    fi
  fi
fi

TODAY=$(date +%Y-%m-%d)

if [ "$SIMULER" = true ]; then
  echo "🔍 Simulation - $PROJECT_NAME : rien ne sera écrit."
else
  echo "🚀 Init - $PROJECT_NAME..."
fi
# La provenance se dit : sans ça, elle se découvrirait dans un fichier commité.
if [ "$NOM_DEPUIS_DEPOT" = true ]; then
  echo "   worktree détecté - nom pris sur le dépôt principal, pas sur $(basename "$PWD")"
fi

# ----------------------------------------------------------------------------
# Dossiers
# DESIGN_CREATED distingue « j'ai créé ./design » de « il existait déjà » :
# sans ça, le rollback supprimerait un dossier design/ préexistant avec tout
# son contenu. Le parent est empilé après ses enfants pour être supprimé en
# dernier (la boucle du rollback dépile à l'envers).
# ----------------------------------------------------------------------------
DESIGN_CREATED=false
DOSSIERS=("./.claude" "./brief")
if [ "$WITH_DESIGN" = true ]; then
  if [ ! -d "./design" ]; then
    DESIGN_CREATED=true
  fi
  DOSSIERS=("./design/maquettes" "${DOSSIERS[@]}")
fi

for dir in "${DOSSIERS[@]}"; do
  if [ ! -d "$dir" ]; then
    if [ "$SIMULER" = false ]; then mkdir -p "$dir"; fi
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
      if [ "$SIMULER" = false ]; then mkdir -p "$dir"; fi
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
if [ "$WITH_DESIGN" = true ]; then

if [ ! -f ./design/contexte.md ]; then
  rendre "$TEMPLATES/design/contexte.md" ./design/contexte.md
  CREATED_FILES+=("./design/contexte.md")
  echo "   ./design/contexte.md - $CREE"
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
  if [ "$SIMULER" = false ]; then : > ./design/maquettes/.gitkeep; fi
  CREATED_FILES+=("./design/maquettes/.gitkeep")
  echo "   ./design/maquettes/.gitkeep - $CREE"
fi

fi  # fin design/

# ============================================================================
# docs/ - les trois outils de cadrage
#
#   architecture.md    → les six piliers. Se remplit au jour zéro, si possible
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
  rendre "$TEMPLATES/docs/README.md" ./docs/README.md
  CREATED_FILES+=("./docs/README.md")
  echo "   ./docs/README.md - $CREE"
else
  echo "   ./docs/README.md - déjà présent, conservé"
fi

# ----------------------------------------------------------------------------
# docs/architecture.md - les six piliers, posés en questions
#
# Les titres seuls ne font pas réfléchir : ce sont les questions qui forcent
# une réponse. « Ce qu'on ne fait pas » est la ligne la plus utile - c'est
# elle qui protège quand on demande six mois plus tard pourquoi ça ne tient
# pas la charge.
# ----------------------------------------------------------------------------
if [ ! -f ./docs/architecture.md ]; then
  rendre "$TEMPLATES/docs/architecture.md" ./docs/architecture.md
  CREATED_FILES+=("./docs/architecture.md")
  echo "   ./docs/architecture.md - $CREE"
else
  echo "   ./docs/architecture.md - déjà présent, conservé"
fi

# ----------------------------------------------------------------------------
# docs/security/owasp.md - une section par référentiel, ajoutée à la demande
#
# Un monorepo a deux surfaces d'attaque : apps/web et apps/backend relèvent du
# Top 10 web, apps/mobile du Mobile Top 10. Les deux checklists tiennent dans
# un seul fichier, parce que la règle du CLAUDE.md global est indexée sur ce
# chemin littéral - la scinder en deux la désactiverait.
#
# D'où une idempotence au niveau de la SECTION et non du fichier : on cherche
# la première colonne du tableau (`| A01 ` ou `| M1 `) et on n'ajoute que ce
# qui manque. `init-project` puis `init-project --mobile` accumulent, dans
# n'importe quel ordre, autant de fois qu'on veut.
#
# Ce repère est le seul qui ne bouge jamais : les colonnes « État » et « Où
# c'est traité » sont celles qu'on remplit, et ce bloc n'y touche pas. Il
# insère des lignes, il n'en modifie ni n'en supprime aucune - à la seule
# exception du titre principal, et uniquement s'il est resté au caractère
# près celui que ce script avait écrit (voir owasp_migrer).
#
# La colonne « Où c'est traité » est celle qui a de la valeur : une case
# cochée sans référence au code réel est décorative et ne passe aucun audit.
# ----------------------------------------------------------------------------
OWASP=./docs/security/owasp.md

# ----------------------------------------------------------------------------
# owasp_bloc - écrit sur stdout la section du référentiel demandé
# ----------------------------------------------------------------------------
owasp_bloc() {
  if [ "$1" = web ]; then
    cat "$TEMPLATES/docs/security/owasp-web.md"
  else
    cat "$TEMPLATES/docs/security/owasp-mobile.md"
  fi
}

# ----------------------------------------------------------------------------
# owasp_inserer - glisse un bloc juste avant le séparateur qui clôt les
# checklists
#
# L'ancre est `---` plutôt que `## Notes` : c'est lui qui marque la fin des
# tableaux, donc le bon point de chute pour toute section suivante. Ancrée des
# deux côtés (^---$), elle ne peut pas confondre avec un séparateur de tableau
# markdown, qui s'écrit |---|---|. Si le séparateur a disparu du fichier, on
# ajoute à la fin plutôt que d'échouer.
# ----------------------------------------------------------------------------
owasp_inserer() {
  local fichier="$1" bloc="$2" tmp
  if grep -q '^---$' "$fichier"; then
    tmp=$(mktemp)
    awk -v b="$bloc" '
      /^---$/ && !fait { while ((getline l < b) > 0) print l; fait=1 }
      { print }
    ' "$fichier" > "$tmp"
    mv "$tmp" "$fichier"
  else
    cat "$bloc" >> "$fichier"
  fi
}

# ----------------------------------------------------------------------------
# owasp_migrer - passe un fichier d'ancien format au format à sections
#
# Les owasp.md générés avant cette version portent le référentiel dans leur
# titre principal et n'ont aucun `##` au-dessus de leur tableau. Y ajouter une
# seconde checklist telle quelle donnerait un titre qui ment sur le contenu.
#
# Deux retouches, aucune si le fichier est déjà au format à sections :
#   1. un titre `##` inséré au-dessus du tableau existant
#   2. le titre principal ramené à « OWASP » - mais UNIQUEMENT s'il est resté
#      au caractère près celui que ce script avait écrit. Le motif est ancré
#      des deux côtés et ne contient aucun joker : la moindre retouche de ta
#      part le fait échouer, et ta version est conservée.
#
# Aucune ligne de tableau n'est lue ni réécrite : les colonnes remplies à la
# main sont hors d'atteinte.
# ----------------------------------------------------------------------------
owasp_migrer() {
  local fichier="$1" tmp titre=""

  if grep -q '^## Web - ' "$fichier" || grep -q '^## Mobile - ' "$fichier"; then
    return 0
  fi

  if grep -q '^| A01 ' "$fichier"; then
    titre="## Web - OWASP Top 10:2025"
  elif grep -q '^| M1 ' "$fichier"; then
    titre="## Mobile - OWASP Mobile Top 10"
  fi

  if [ -n "$titre" ]; then
    tmp=$(mktemp)
    awk -v t="$titre" '
      /^\| # \| Point / && !fait { print t; print ""; fait=1 }
      { print }
    ' "$fichier" > "$tmp"
    mv "$tmp" "$fichier"
  fi

  # Titre principal ramené à « OWASP ». Comparaison d'égalité stricte sur la
  # ligne 1, pas de motif : le titre n'est réécrit que s'il est resté au
  # caractère près celui que ce script avait écrit - donc s'il n'y a rien de
  # l'utilisateur à perdre. La moindre retouche, un accent, un tiret long, et
  # sa version est conservée.
  #
  # En awk et non en `sed -i`, dont l'option diffère entre BSD (macOS, qui
  # exige un argument) et GNU : le script n'appelle sed nulle part, et ne
  # détecte donc aucun OS.
  tmp=$(mktemp)
  awk '
    NR == 1 && ($0 == "# Sécurité - OWASP Top 10:2025" || $0 == "# Sécurité - OWASP Mobile Top 10") {
      print "# Sécurité - OWASP"
      next
    }
    { print }
  ' "$fichier" > "$tmp"
  mv "$tmp" "$fichier"
}

# Les référentiels demandés, dans l'ordre où ils apparaîtront dans le fichier.
# --web et --mobile ne s'excluent pas : un monorepo a deux surfaces d'attaque,
# et les deux checklists tiennent dans un seul owasp.md - la règle du CLAUDE.md
# global étant indexée sur ce chemin littéral, la scinder la désactiverait.
OWASP_DEMANDES=""
if [ "$WEB" = true ]; then OWASP_DEMANDES="web"; fi
if [ "$MOBILE" = true ]; then OWASP_DEMANDES="$OWASP_DEMANDES mobile"; fi

# Le squelette ne contient aucune checklist : en-tête, séparateur, notes. Les
# sections viennent s'insérer entre l'en-tête et le séparateur.
OWASP_NEUF=false
if [ ! -f "$OWASP" ]; then
  rendre "$TEMPLATES/docs/security/owasp-entete.md" "$OWASP"
  CREATED_FILES+=("$OWASP")
  OWASP_NEUF=true
fi

# Une seule photo et une seule migration par lancement, même si les deux
# checklists sont demandées : la seconde itération travaille sur un fichier
# déjà au format à sections, et re-photographier écraserait l'état d'origine
# par un état intermédiaire.
OWASP_PHOTO=false
OWASP_PREMIERE=""   # set -u interdit une variable non initialisée

for OWASP_NOM in $OWASP_DEMANDES; do
  if [ "$OWASP_NOM" = web ]; then
    OWASP_MARQ='^| A01 '
  else
    OWASP_MARQ='^| M1 '
  fi

  # En simulation le fichier peut ne pas exister : grep échouerait et le trap
  # ERR déclencherait un rollback pour une lecture. On teste sa présence.
  if [ -f "$OWASP" ] && grep -q "$OWASP_MARQ" "$OWASP"; then
    echo "   $OWASP - checklist $OWASP_NOM déjà présente, conservée"
    continue
  fi

  # La machinerie d'insertion réécrit le fichier : en simulation on s'arrête
  # au constat, la section manque et serait ajoutée.
  if [ "$SIMULER" = true ]; then
    if [ "$OWASP_NEUF" = true ] && [ "$OWASP_PREMIERE" != posee ]; then
      echo "   $OWASP - $CREE (checklist $OWASP_NOM)"
      OWASP_PREMIERE=posee
    else
      echo "   $OWASP - checklist $OWASP_NOM $AJOUTEE"
    fi
    continue
  fi

  # Fichier préexistant : on le photographie avant d'y toucher, pour que le
  # rollback puisse le rendre à l'octet près.
  if [ "$OWASP_NEUF" = false ] && [ "$OWASP_PHOTO" = false ]; then
    snapshot "$OWASP"
    owasp_migrer "$OWASP"
    OWASP_PHOTO=true
  fi

  OWASP_TMP=$(mktemp)
  owasp_bloc "$OWASP_NOM" > "$OWASP_TMP"
  owasp_inserer "$OWASP" "$OWASP_TMP"
  rm -f "$OWASP_TMP"

  if [ "$OWASP_NEUF" = true ] && [ "$OWASP_PREMIERE" != posee ]; then
    echo "   $OWASP - $CREE (checklist $OWASP_NOM)"
    OWASP_PREMIERE=posee
  else
    echo "   $OWASP - checklist $OWASP_NOM $AJOUTEE"
  fi
done

# ----------------------------------------------------------------------------
# docs/adr/0000-template.md - modèle à copier
# Quoté (<< 'EOF') : le contenu ne doit subir aucune substitution.
# ----------------------------------------------------------------------------
if [ ! -f ./docs/adr/0000-template.md ]; then
  rendre "$TEMPLATES/docs/adr/0000-template.md" ./docs/adr/0000-template.md
  CREATED_FILES+=("./docs/adr/0000-template.md")
  echo "   ./docs/adr/0000-template.md - $CREE"
else
  echo "   ./docs/adr/0000-template.md - déjà présent, conservé"
fi

# ----------------------------------------------------------------------------
# docs/adr/0001 - amorce le dossier et sert d'exemple du format
# ----------------------------------------------------------------------------
if [ ! -f ./docs/adr/0001-utiliser-les-adr.md ]; then
  rendre "$TEMPLATES/docs/adr/0001-utiliser-les-adr.md" ./docs/adr/0001-utiliser-les-adr.md
  CREATED_FILES+=("./docs/adr/0001-utiliser-les-adr.md")
  echo "   ./docs/adr/0001-utiliser-les-adr.md - $CREE"
else
  echo "   ./docs/adr/0001-utiliser-les-adr.md - déjà présent, conservé"
fi

# ----------------------------------------------------------------------------
# docs/adr/nouvel-adr.sh - le helper qui rend le déclencheur applicable
#
# AGENTS.md dit « une décision tranchée -> un ADR ». Entre la règle et le
# fichier, il y avait cinq gestes : trouver le numéro suivant, copier le
# modèle, fabriquer le nom de fichier, remplacer titre/date/statut, ajouter la
# ligne d'index. C'est là que les ADR meurent - pas par désaccord sur leur
# utilité, par cinq gestes de trop au moment où on veut retourner coder.
#
# Livré dans le projet et non dans studio-scripts : le déclencheur voyage avec
# le dépôt, l'outil doit voyager avec lui. Sinon un dev qui clone a la règle
# sans le moyen de l'appliquer.
# ----------------------------------------------------------------------------
if [ ! -f ./docs/adr/nouvel-adr.sh ]; then
  rendre "$TEMPLATES/docs/adr/nouvel-adr.sh" ./docs/adr/nouvel-adr.sh
  CREATED_FILES+=("./docs/adr/nouvel-adr.sh")
  echo "   ./docs/adr/nouvel-adr.sh - $CREE"
else
  echo "   ./docs/adr/nouvel-adr.sh - déjà présent, conservé"
fi

# ----------------------------------------------------------------------------
# docs/adr/README.md - vue d'ensemble
# Répond au confort du fichier unique (tout voir d'un coup d'œil) sans en
# payer les coûts : un fichier par décision, un index pour les parcourir.
# ----------------------------------------------------------------------------
if [ ! -f ./docs/adr/README.md ]; then
  rendre "$TEMPLATES/docs/adr/README.md" ./docs/adr/README.md
  CREATED_FILES+=("./docs/adr/README.md")
  echo "   ./docs/adr/README.md - $CREE"
else
  echo "   ./docs/adr/README.md - déjà présent, conservé"
fi

# ----------------------------------------------------------------------------
# CHANGELOG.md - historique des versions, format Keep a Changelog + SemVer
#
# Engendré par changelog.sh, jamais écrit à la main : une ligne par PR
# fusionnée en squash, dont le titre est rédigé pour le lecteur qui ne
# déroulera pas l'historique - un jury de certification, un client. Seules
# les versions taguées y figurent.
#
# Le modèle est la sortie exacte de changelog.sh sans aucun tag : le contrôle
# CI passe dès le commit initial, sans régénération.
#
# Racine du projet, pas docs/ : c'est la convention Keep a Changelog, et
# GitHub/GitLab l'affichent automatiquement à cet emplacement.
# ----------------------------------------------------------------------------
if [ ! -f ./CHANGELOG.md ]; then
  rendre "$TEMPLATES/CHANGELOG.md" ./CHANGELOG.md
  CREATED_FILES+=("./CHANGELOG.md")
  echo "   ./CHANGELOG.md - $CREE"
else
  echo "   ./CHANGELOG.md - déjà présent, conservé"
fi

# ----------------------------------------------------------------------------
# changelog.sh - engendre CHANGELOG.md, et contrôle les types de commit
#
# Copié, pas appelé depuis ce dépôt : la CI du projet n'y a pas accès, et le
# projet vit sa vie. Le modèle est identique octet pour octet au changelog.sh
# de ce dépôt, un test y veille.
#
# À la racine et non dans .ci/ : c'est une commande humaine, lancée à chaque
# version publiée, et l'en-tête du CHANGELOG qu'il écrit la nomme ainsi.
# Appelé via `bash`, jamais par son bit exécutable : celui-ci ne survit pas
# à un clone depuis Windows, où core.fileMode est désactivé.
# ----------------------------------------------------------------------------
if [ ! -f ./changelog.sh ]; then
  rendre "$TEMPLATES/changelog.sh" ./changelog.sh
  CREATED_FILES+=("./changelog.sh")
  echo "   ./changelog.sh - $CREE"
else
  echo "   ./changelog.sh - déjà présent, conservé"
fi

fi  # fin WITH_DOCS

# ============================================================================
# Protection du CHANGELOG - contrôles CI, deux forges
#
# Le CHANGELOG s'engendre depuis les titres de PR. Rien n'y entre si le titre
# n'a pas de type connu : changelog.sh ignore ce type en silence. D'où :
#
#   changelog.sh --verifier -> le fichier commité correspond à l'historique
#   changelog.sh --titre    -> le titre de la PR/MR a un type connu
#   changelog.sh --plage    -> les commits arrivés sur main aussi (filet)
#   template PR/MR          -> rappelle que le titre devient la ligne
#   config CI               -> lance ces contrôles et celui des ADR
#
# Seule la config CI est spécifique à la forge : GitHub et GitLab ne lisent
# pas le même fichier et n'exposent pas les mêmes variables. D'où --gitlab.
#
# Conditionné à WITH_DOCS : sans docs/, il n'y a pas de CHANGELOG.md, donc
# rien à protéger.
# ============================================================================
if [ "$WITH_DOCS" = true ]; then

if [ ! -d "./.ci" ]; then
  if [ "$SIMULER" = false ]; then mkdir -p "./.ci"; fi
  CREATED_DIRS+=("./.ci")
fi

# ----------------------------------------------------------------------------
# .ci/check-adr.sh - la réponse à « Décision structurante » du template
#
# Lit la description de la PR/MR, que chaque forge expose sous un nom
# différent : la config CI la passe dans PR_BODY. Un « Oui » coché exige un
# nouvel ADR dans le diff ; aucune case cochée fait échouer. Un « Non » coché
# à tort passe : aucun diff ne dit qu'une décision a été tranchée.
# ----------------------------------------------------------------------------
if [ ! -f ./.ci/check-adr.sh ]; then
  rendre "$TEMPLATES/.ci/check-adr.sh" ./.ci/check-adr.sh
  CREATED_FILES+=("./.ci/check-adr.sh")
  echo "   ./.ci/check-adr.sh - $CREE"
else
  echo "   ./.ci/check-adr.sh - déjà présent, conservé"
fi

# Les signaux propres au projet. Livré sans ligne active : la stack n'est
# souvent pas choisie au scaffold, et les défauts du script couvrent les
# stacks courantes. Le fichier se complète le jour où elle l'est.
if [ ! -f ./.ci/adr-signaux.txt ]; then
  rendre "$TEMPLATES/.ci/adr-signaux.txt" ./.ci/adr-signaux.txt
  CREATED_FILES+=("./.ci/adr-signaux.txt")
  echo "   ./.ci/adr-signaux.txt - $CREE"
else
  echo "   ./.ci/adr-signaux.txt - déjà présent, conservé"
fi

if [ "$GITLAB" = true ]; then

# ----------------------------------------------------------------------------
# GitLab - les templates vivent dans un dossier, un fichier par entrée du
# menu déroulant. Default.md est appliqué automatiquement, sauf si le champ
# « Default description template » est rempli côté projet : ce réglage-là
# l'emporte sur le fichier, sans prévenir.
# ----------------------------------------------------------------------------
GITLAB_DIR_CREATED=false
if [ ! -d "./.gitlab" ]; then
  GITLAB_DIR_CREATED=true
fi
if [ ! -d "./.gitlab/merge_request_templates" ]; then
  if [ "$SIMULER" = false ]; then mkdir -p "./.gitlab/merge_request_templates"; fi
  CREATED_DIRS+=("./.gitlab/merge_request_templates")
fi
if [ "$GITLAB_DIR_CREATED" = true ]; then
  CREATED_DIRS+=("./.gitlab")
fi

if [ ! -f ./.gitlab/merge_request_templates/Default.md ]; then
  rendre "$TEMPLATES/.gitlab/merge_request_templates/Default.md" ./.gitlab/merge_request_templates/Default.md "$CASE_DESIGN"
  CREATED_FILES+=("./.gitlab/merge_request_templates/Default.md")
  echo "   ./.gitlab/merge_request_templates/Default.md - $CREE"
else
  echo "   ./.gitlab/merge_request_templates/Default.md - déjà présent, conservé"
fi

# ----------------------------------------------------------------------------
# GIT_DEPTH: 0 est obligatoire - GitLab clone en superficiel (50 commits par
# défaut) : ni les tags ni la base de fusion ne seraient dans le clone.
#
# La règle merge_request_event l'est tout autant pour les jobs de MR : hors
# contexte MR, le titre et la base de fusion sont vides. Le job des commits,
# lui, ne tourne que sur la branche par défaut.
#
# Les jobs seuls ne bloquent rien : cocher « Pipelines must succeed » dans
# Settings > Merge requests > Merge checks, et imposer le squash.
# ----------------------------------------------------------------------------
if [ ! -f ./.gitlab-ci.yml ]; then
  rendre "$TEMPLATES/.gitlab-ci.yml" ./.gitlab-ci.yml
  CREATED_FILES+=("./.gitlab-ci.yml")
  echo "   ./.gitlab-ci.yml - $CREE"
else
  echo "   ./.gitlab-ci.yml - déjà présent, conservé"
fi

fi

if [ "$GITHUB" = true ]; then

# ----------------------------------------------------------------------------
# GitHub - un seul fichier de template, à un emplacement imposé.
# ----------------------------------------------------------------------------
GITHUB_DIR_CREATED=false
if [ ! -d "./.github" ]; then
  GITHUB_DIR_CREATED=true
fi
if [ ! -d "./.github/workflows" ]; then
  if [ "$SIMULER" = false ]; then mkdir -p "./.github/workflows"; fi
  CREATED_DIRS+=("./.github/workflows")
fi
if [ "$GITHUB_DIR_CREATED" = true ]; then
  CREATED_DIRS+=("./.github")
fi

if [ ! -f ./.github/pull_request_template.md ]; then
  rendre "$TEMPLATES/.github/pull_request_template.md" ./.github/pull_request_template.md "$CASE_DESIGN"
  CREATED_FILES+=("./.github/pull_request_template.md")
  echo "   ./.github/pull_request_template.md - $CREE"
else
  echo "   ./.github/pull_request_template.md - déjà présent, conservé"
fi

# ----------------------------------------------------------------------------
# fetch-depth: 0 est obligatoire - sans l'historique complet, ni les tags ni
# la base de fusion ne sont dans le clone, et les comparaisons échouent.
#
# Le job seul ne bloque rien : le déclarer « required » dans
# Settings > Branches > règle de protection, et n'autoriser que le squash,
# message par défaut « Pull request title ».
# ----------------------------------------------------------------------------
if [ ! -f ./.github/workflows/changelog.yml ]; then
  rendre "$TEMPLATES/.github/workflows/changelog.yml" ./.github/workflows/changelog.yml
  CREATED_FILES+=("./.github/workflows/changelog.yml")
  echo "   ./.github/workflows/changelog.yml - $CREE"
else
  echo "   ./.github/workflows/changelog.yml - déjà présent, conservé"
fi

fi

fi  # fin protection CHANGELOG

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
  rendre "$TEMPLATES/brief/README.md" ./brief/README.md
  CREATED_FILES+=("./brief/README.md")
  echo "   ./brief/README.md - $CREE"
else
  echo "   ./brief/README.md - déjà présent, conservé"
fi

# ----------------------------------------------------------------------------
# AGENTS.md + CLAUDE.md - les règles de maintenance voyagent avec le projet
#
# Sans eux, un dépôt cloné arrive avec des fichiers de suivi vides et aucune
# indication de quand les remplir : la règle reste sur la machine de celui qui
# a créé le projet. C'est le seul endroit où l'écrire pour qu'elle survive au
# clone.
#
# AGENTS.md porte le contenu, c'est la convention neutre. CLAUDE.md n'est
# qu'un pont d'une ligne : Claude Code lit CLAUDE.md et non AGENTS.md. Un
# symlink ferait l'affaire, mais exige des droits administrateur sous Windows.
#
# Ce ne sont pas des placeholders - raison pour laquelle le CLAUDE.md généré
# avait été retiré. Ces fichiers ont du contenu utile dès la première seconde.
# ----------------------------------------------------------------------------
# Le pont peut manquer : un CLAUDE.md déjà écrit par le dev est conservé tel
# quel, et AGENTS.md se retrouve orphelin - créé, mais lu par personne, vu
# que Claude Code lit CLAUDE.md. Signalé en fin de sortie et jamais corrigé
# d'office : ajouter un import dans le fichier du dev changerait ce que
# l'agent lit sans qu'il l'ait demandé.
PONT_ABSENT=false

if [ ! -f ./AGENTS.md ]; then
  rendre "$TEMPLATES/AGENTS.md" ./AGENTS.md
  CREATED_FILES+=("./AGENTS.md")
  echo "   ./AGENTS.md - $CREE"
else
  echo "   ./AGENTS.md - déjà présent, conservé"
fi

if [ ! -f ./CLAUDE.md ]; then
  rendre "$TEMPLATES/CLAUDE.md" ./CLAUDE.md
  CREATED_FILES+=("./CLAUDE.md")
  echo "   ./CLAUDE.md - $CREE (pont vers AGENTS.md)"
else
  echo "   ./CLAUDE.md - déjà présent, conservé"
  # -F et non -x : l'import peut être indenté, ou suivi d'un commentaire
  # sur la même ligne. Seule sa présence compte, pas sa forme exacte.
  if ! grep -qF '@AGENTS.md' ./CLAUDE.md; then PONT_ABSENT=true; fi
fi

# ----------------------------------------------------------------------------
# .gitattributes - fins de ligne normalisées en LF
# Évite les diffs entiers en CRLF/LF entre Windows et les runners CI.
# ----------------------------------------------------------------------------
if [ ! -f ./.gitattributes ]; then
  if [ "$SIMULER" = false ]; then echo '* text=auto eol=lf' > ./.gitattributes; fi
  CREATED_FILES+=("./.gitattributes")
  echo "   .gitattributes - $CREE (eol=lf)"
fi

# Pas de `CHANGELOG.md merge=union` : il servait aux entrées écrites à la
# main sous [Non publié] par deux branches à la fois. Un CHANGELOG engendré
# ne bouge qu'à la régénération ; deux régénérations concurrentes doivent
# conflitter et se refaire, pas s'empiler en silence.

# ----------------------------------------------------------------------------
# .gitignore
#
# Ne sont ignorés que les fichiers personnels ou qui ne t'appartiennent pas :
#   - brief/                      -> documents client, ne quittent pas la machine
#   - .claude/settings.local.json -> permissions perso, écrit par Claude Code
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
  if [ "$SIMULER" = false ]; then touch ./.gitignore; fi
  CREATED_FILES+=("./.gitignore")
fi

for entry in "brief/" ".claude/settings.local.json"; do
  if [ ! -f ./.gitignore ] || ! grep -qxF "$entry" ./.gitignore; then
    if [ "$SIMULER" = false ]; then echo "$entry" >> ./.gitignore; fi
    ADDED_GITIGNORE_ENTRIES+=("$entry")
    echo "   .gitignore - $entry $AJOUTE"
  fi
done

# ----------------------------------------------------------------------------
# .claude/settings.json - config Claude Code partagée du projet
# Fichier commité : permissions, hooks. Les secrets n'y ont pas leur place,
# et les serveurs MCP vont dans .mcp.json à la racine.
# ----------------------------------------------------------------------------
if [ ! -f ./.claude/settings.json ]; then
  if [ "$SIMULER" = false ]; then echo '{}' > ./.claude/settings.json; fi
  CREATED_FILES+=("./.claude/settings.json")
fi

echo ""
echo "✅ Structure prête :"
echo "   .gitattributes       - fins de ligne LF (commité)"
if [ "$WITH_DESIGN" = true ]; then
  echo "   ./design/contexte.md - design system Alexis (commité)"
  echo "   ./design/maquettes/  - maquettes HTML (commitées)"
fi
echo "   ./brief/            - documents client (ignorés par git)"
echo "   ./.claude/           - config, skills et agents (commité)"
echo "   ./AGENTS.md          - règles de maintenance pour les agents (commité)"
echo "   ./.claude/settings.local.json - perso (ignoré par git)"
if [ "$WITH_DOCS" = true ]; then
  echo "   ./docs/architecture.md   - les six piliers, à remplir au démarrage"
  echo "   ./docs/security/owasp.md - checklist, à remplir feature par feature"
  echo "   ./docs/adr/              - une décision = un fichier"
  echo "   ./CHANGELOG.md           - engendré, une ligne par titre de PR"
  echo "   ./changelog.sh           - le régénère à chaque version taguée"
  echo "   ./.ci/check-adr.sh       - vérif ADR si décision structurante"
  echo "   ./.ci/adr-signaux.txt    - signaux propres à la stack, à compléter"
  if [ "$GITLAB" = true ]; then
    echo "   ./.gitlab/               - template MR (commité)"
    echo "   ./.gitlab-ci.yml         - job CI bloquant (commité)"
  fi
  if [ "$GITHUB" = true ]; then
    echo "   ./.github/               - template PR + job CI (commité)"
  fi
fi
echo ""

# ----------------------------------------------------------------------------
# Init git
# Le commit initial n'a lieu que si le dépôt vient d'être créé par ce script.
# Sur un dépôt existant, on ne touche à rien : l'historique appartient au projet.
# ----------------------------------------------------------------------------
# En simulation, aucun git init, aucun add, aucun commit : ce sont les seules
# écritures qui sortent du dossier de travail pour toucher un historique.
if [ "$SIMULER" = true ]; then
  if [ -e ./.git ]; then
    echo "   git - repo déjà existant, rien à faire"
  else
    echo "   git - le repo serait initialisé, avec un commit initial ciblé"
  fi
elif ! command -v git &> /dev/null; then
  echo "⚠️  git non trouvé - init ignoré"
else
  # -e et non -d : dans un git worktree, .git n'est pas un dossier mais un
  # fichier d'une ligne pointant vers le dépôt principal. Avec -d, le garde
  # ne le reconnaissait pas, le script se croyait dans un dossier vierge et
  # posait un commit « init: structure projet - <nom du worktree> » sur la
  # branche de feature. Sans dégât - git répond « Reinitialized existing
  # repository » - mais l'historique est pollué et le nom du projet est faux.
  #
  # Ça compte : le CLAUDE.md global impose une worktree par feature, donc
  # c'est le cas courant et non le cas limite. Et c'est ce même garde qui
  # arme GIT_INITIALIZED, dont le rollback fait `rm -rf ./.git`.
  if [ ! -e ./.git ]; then
    # Branche nommée explicitement : les modèles supposent main
    # (le workflow GitHub, AGENTS.md). Sans elle, git suit
    # init.defaultBranch, et à défaut master : le projet naissait sur une
    # branche que sa propre doc ne nomme pas.
    #
    # -c init.defaultBranch plutôt que l'option -b, qui demande git 2.28 :
    # une clé de config inconnue passée par -c est ignorée sans erreur par
    # les versions antérieures, et le symbolic-ref qui suit rattrape alors
    # le coup. Il est sans risque : HEAD n'a pas encore de commit, le
    # renommer ne réécrit qu'une référence.
    #
    # Passer par -c plutôt que par git init seul évite aussi le pavé de
    # hint sur le nom de branche par défaut, que git affiche tant que
    # init.defaultBranch n'est pas défini.
    git -c init.defaultBranch=main init
    git symbolic-ref HEAD refs/heads/main

    # Ajout ciblé : seuls les fichiers créés par ce script entrent dans le
    # commit initial. Un `git add .` embarquerait tout ce qui traînait déjà
    # dans le dossier - brouillons, fichiers d'un autre outil, secrets.
    # Le .gitignore s'y ajoute s'il a été modifié sans avoir été créé (cas
    # d'un fichier préexistant dans un dossier sans dépôt).
    TO_ADD=(${CREATED_FILES[@]+"${CREATED_FILES[@]}"})
    # Un fichier préexistant qu'on a enrichi (owasp.md) doit entrer dans le
    # commit initial au même titre qu'un fichier créé.
    for s in ${SNAPSHOTS[@]+"${SNAPSHOTS[@]}"}; do
      TO_ADD+=("${s%%|*}")
    done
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
      git commit -m "init: structure projet - $PROJECT_NAME (init-project v$VERSION)"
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

# Un projet né avant la v3 tient son CHANGELOG à la main, contrôlé par
# .ci/check-changelog.sh. La relance est additive : elle pose changelog.sh à
# côté sans rien retirer, et les deux dispositifs se contredisent. Le script
# ne migre pas un fichier qu'il n'a pas le droit de réécrire, il le dit -
# en simulation comme en vrai, puisque c'est là qu'on regarde avant d'agir.
if [ -f ./.ci/check-changelog.sh ]; then
  echo ""
  echo "⚠️  .ci/check-changelog.sh est présent : ce projet tient son CHANGELOG"
  echo "   à la main (init-project v2). La relance n'en retire rien. Pour passer"
  echo "   au CHANGELOG engendré, suivre « Passer un projet v2 au CHANGELOG"
  echo "   engendré » dans le README d'init-project."
fi

echo ""
if [ "$SIMULER" = true ]; then
  echo "🔍 Simulation terminée - aucun fichier écrit, aucun dossier créé."
  echo "   Relance sans --simuler pour appliquer."
  exit 0
fi
echo "✅ Projet prêt."
if [ "$PONT_ABSENT" = true ]; then
  echo "⚠️  ./CLAUDE.md ne contient pas @AGENTS.md : les règles de maintenance"
  echo "   d'AGENTS.md ne seront lues par aucun agent. Ajouter l'import en tête"
  echo "   de ton CLAUDE.md - le script ne modifie pas un fichier que tu as"
  echo "   écrit, même pour une seule ligne."
else
  echo "💡 AGENTS.md porte les règles de maintenance. Lance /init une fois la"
  echo "   stack en place : les instructions propres au projet se placent sous"
  echo "   l'import, dans CLAUDE.md."
fi
