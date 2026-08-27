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
# État du rollback
# Chaque création est enregistrée ici au fur et à mesure. En cas d'erreur,
# rollback() se sert de ces listes pour défaire exactement ce qui a été fait -
# et rien d'autre. Un fichier déjà présent avant le lancement n'y entre jamais.
# ----------------------------------------------------------------------------
CREATED_FILES=()
CREATED_DIRS=()
ADDED_GITIGNORE_ENTRIES=()
ADDED_GITATTRIBUTES_ENTRIES=()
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

  for entry in ${ADDED_GITATTRIBUTES_ENTRIES[@]+"${ADDED_GITATTRIBUTES_ENTRIES[@]}"}; do
    remove_entry ./.gitattributes "$entry"
    echo "   .gitattributes - $entry retiré"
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
# Options
#   --mobile   → checklist OWASP Mobile Top 10 au lieu du Top 10 web
#   --no-docs  → ne génère pas docs/ (projet de design pur, POC jetable)
# ----------------------------------------------------------------------------
MOBILE=false
WITH_DOCS=true
GITLAB=false

for arg in "$@"; do
  case "$arg" in
    --mobile)  MOBILE=true ;;
    --no-docs) WITH_DOCS=false ;;
    --gitlab)  GITLAB=true ;;
    *)
      echo "⚠️  Option inconnue : $arg"
      echo "    Options valides : --mobile, --no-docs, --gitlab"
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

# Même logique pour --gitlab : sans CHANGELOG.md, il n'y a rien à protéger.
if [ "$GITLAB" = true ] && [ "$WITH_DOCS" = false ]; then
  echo "⚠️  --gitlab ignoré : sans docs/, il n'y a pas de CHANGELOG.md à protéger."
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
    cat << 'WEBEOF'
## Web - OWASP Top 10:2025

> ⚠️ Vérifier la version en cours sur https://owasp.org/Top10/ avant tout
> usage en livrable.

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

WEBEOF
  else
    cat << 'MOBEOF'
## Mobile - OWASP Mobile Top 10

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

MOBEOF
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

# Le référentiel visé par ce lancement. --mobile ne remplace plus rien : il
# désigne simplement la checklist dont on veut s'assurer la présence.
if [ "$MOBILE" = false ]; then
  OWASP_NOM=web
  OWASP_MARQ='^| A01 '
else
  OWASP_NOM=mobile
  OWASP_MARQ='^| M1 '
fi

# Le squelette ne contient aucune checklist : en-tête, séparateur, notes. Les
# sections viennent s'insérer entre l'en-tête et le séparateur.
OWASP_NEUF=false
if [ ! -f "$OWASP" ]; then
  cat > "$OWASP" << EOF
# Sécurité - OWASP

Créé le $TODAY · Dernière revue : -

> Se remplit **feature par feature**, pas au démarrage.
> États : \`fait\` · \`non applicable\` · \`à faire\`

---

## Notes

<!-- Exceptions assumées, points à revoir avant prod -->
EOF
  CREATED_FILES+=("$OWASP")
  OWASP_NEUF=true
fi

if grep -q "$OWASP_MARQ" "$OWASP"; then
  echo "   $OWASP - checklist $OWASP_NOM déjà présente, conservée"
else
  # Fichier préexistant : on le photographie avant d'y toucher, pour que le
  # rollback puisse le rendre à l'octet près.
  if [ "$OWASP_NEUF" = false ]; then
    snapshot "$OWASP"
    owasp_migrer "$OWASP"
  fi

  OWASP_TMP=$(mktemp)
  owasp_bloc "$OWASP_NOM" > "$OWASP_TMP"
  owasp_inserer "$OWASP" "$OWASP_TMP"
  rm -f "$OWASP_TMP"

  if [ "$OWASP_NEUF" = true ]; then
    echo "   $OWASP - créé (checklist $OWASP_NOM)"
  else
    echo "   $OWASP - checklist $OWASP_NOM ajoutée"
  fi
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

# ============================================================================
# Protection du CHANGELOG - trois fichiers, deux forges
#
# Le CHANGELOG est écrit à la main : c'est un livrable relu par un humain
# (jury, client), pas un journal de commits. Rien ne le génère, donc rien ne
# garantit qu'il soit à jour - d'où ces trois fichiers :
#
#   .ci/check-changelog.sh  -> la logique, commune aux deux forges et
#                              lançable en local avant de pousser
#   template PR/MR          -> rappelle au bon moment
#   config CI               -> fait échouer la fusion si l'entrée manque
#
# Seule la config CI est spécifique à la forge : GitHub et GitLab ne lisent
# pas le même fichier et n'exposent pas les mêmes variables. D'où --gitlab.
#
# Conditionné à WITH_DOCS : sans docs/, il n'y a pas de CHANGELOG.md, donc
# rien à protéger.
# ============================================================================
if [ "$WITH_DOCS" = true ]; then

if [ ! -d "./.ci" ]; then
  mkdir -p "./.ci"
  CREATED_DIRS+=("./.ci")
fi

# ----------------------------------------------------------------------------
# .ci/check-changelog.sh - la vérification elle-même
#
# git merge-base plutôt que la comparaison directe : GitHub fournit la pointe
# de la branche cible, qui a pu avancer depuis le départ de la branche, et
# comparer à elle ferait apparaître le travail des autres. GitLab fournit
# déjà la base de fusion. merge-base ramène les deux au même point - appelé
# sur une base de fusion, il la renvoie inchangée.
#
# Appelé via `bash`, jamais par son bit exécutable : celui-ci ne survit pas
# à un clone depuis Windows, où core.fileMode est désactivé.
# ----------------------------------------------------------------------------
if [ ! -f ./.ci/check-changelog.sh ]; then
  cat > ./.ci/check-changelog.sh << 'CHECKEOF'
#!/usr/bin/env bash
set -Eeuo pipefail
# Vérifie que CHANGELOG.md fait partie des fichiers modifiés par la PR/MR.
#
# Usage : bash .ci/check-changelog.sh <base>
#   base = branche cible (GitHub) ou base de fusion (GitLab)
#
# En local, avant de pousser :  bash .ci/check-changelog.sh main

BASE="${1:?usage: check-changelog.sh <base>}"
BASE_SHA=$(git merge-base "$BASE" HEAD)

if git diff --name-only "$BASE_SHA" HEAD | grep -qx 'CHANGELOG.md'; then
  echo "✅ CHANGELOG.md mis à jour"
else
  echo "❌ CHANGELOG.md non modifié."
  echo "   Ajoute une entrée sous [Non publié], ou pose le label skip-changelog."
  exit 1
fi
CHECKEOF
  CREATED_FILES+=("./.ci/check-changelog.sh")
  echo "   ./.ci/check-changelog.sh - créé"
else
  echo "   ./.ci/check-changelog.sh - déjà présent, conservé"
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
  mkdir -p "./.gitlab/merge_request_templates"
  CREATED_DIRS+=("./.gitlab/merge_request_templates")
fi
if [ "$GITLAB_DIR_CREATED" = true ]; then
  CREATED_DIRS+=("./.gitlab")
fi

if [ ! -f ./.gitlab/merge_request_templates/Default.md ]; then
  cat > ./.gitlab/merge_request_templates/Default.md << 'MREOF'
## Changements

<!-- Ce que fait cette MR, en une ou deux phrases. -->

## Checklist

- [ ] `CHANGELOG.md` : une entrée sous `[Non publié]`
- [ ] `docs/adr/` : un ADR si une décision structurante a été prise
- [ ] `docs/security/owasp.md` : ligne à jour si auth / données / entrées
- [ ] `design/contexte.md` : à jour si une valeur de design a été introduite

<!-- MR sans impact fonctionnel (typo, CI) : pose le label skip-changelog,
     la vérification automatique sera ignorée. -->
MREOF
  CREATED_FILES+=("./.gitlab/merge_request_templates/Default.md")
  echo "   ./.gitlab/merge_request_templates/Default.md - créé"
else
  echo "   ./.gitlab/merge_request_templates/Default.md - déjà présent, conservé"
fi

# ----------------------------------------------------------------------------
# GIT_DEPTH: 0 est obligatoire - GitLab clone en superficiel (50 commits par
# défaut) et la base de fusion serait absente du clone.
#
# La règle merge_request_event l'est tout autant : hors contexte MR, la
# variable de base de fusion est vide et la comparaison porte sur n'importe
# quoi.
#
# Le job seul ne bloque rien : cocher « Pipelines must succeed » dans
# Settings > Merge requests > Merge checks.
# ----------------------------------------------------------------------------
if [ ! -f ./.gitlab-ci.yml ]; then
  cat > ./.gitlab-ci.yml << 'CIEOF'
verifie:changelog:
  stage: test
  image: alpine:latest
  variables:
    GIT_DEPTH: 0
  rules:
    - if: $CI_PIPELINE_SOURCE == "merge_request_event"
  before_script:
    - apk add --no-cache git bash
  script:
    - |
      if echo "$CI_MERGE_REQUEST_LABELS" | tr ',' '\n' | grep -qx 'skip-changelog'; then
        echo "Label skip-changelog present - verification ignoree."
        exit 0
      fi
      bash .ci/check-changelog.sh "$CI_MERGE_REQUEST_DIFF_BASE_SHA"
CIEOF
  CREATED_FILES+=("./.gitlab-ci.yml")
  echo "   ./.gitlab-ci.yml - créé"
else
  echo "   ./.gitlab-ci.yml - déjà présent, conservé"
fi

else

# ----------------------------------------------------------------------------
# GitHub - un seul fichier de template, à un emplacement imposé.
# ----------------------------------------------------------------------------
GITHUB_DIR_CREATED=false
if [ ! -d "./.github" ]; then
  GITHUB_DIR_CREATED=true
fi
if [ ! -d "./.github/workflows" ]; then
  mkdir -p "./.github/workflows"
  CREATED_DIRS+=("./.github/workflows")
fi
if [ "$GITHUB_DIR_CREATED" = true ]; then
  CREATED_DIRS+=("./.github")
fi

if [ ! -f ./.github/pull_request_template.md ]; then
  cat > ./.github/pull_request_template.md << 'PREOF'
## Changements

<!-- Ce que fait cette PR, en une ou deux phrases. -->

## Checklist

- [ ] `CHANGELOG.md` : une entrée sous `[Non publié]`
- [ ] `docs/adr/` : un ADR si une décision structurante a été prise
- [ ] `docs/security/owasp.md` : ligne à jour si auth / données / entrées
- [ ] `design/contexte.md` : à jour si une valeur de design a été introduite

<!-- PR sans impact fonctionnel (typo, CI) : pose le label skip-changelog,
     la vérification automatique sera ignorée. -->
PREOF
  CREATED_FILES+=("./.github/pull_request_template.md")
  echo "   ./.github/pull_request_template.md - créé"
else
  echo "   ./.github/pull_request_template.md - déjà présent, conservé"
fi

# ----------------------------------------------------------------------------
# fetch-depth: 0 est obligatoire - sans l'historique complet, la base de
# fusion n'est pas dans le clone et la comparaison échoue.
#
# Le job seul ne bloque rien : le déclarer « required » dans
# Settings > Branches > règle de protection.
# ----------------------------------------------------------------------------
if [ ! -f ./.github/workflows/changelog.yml ]; then
  cat > ./.github/workflows/changelog.yml << 'WFEOF'
name: changelog

on:
  pull_request:
    types: [opened, synchronize, reopened, labeled, unlabeled]

jobs:
  verifie:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0

      - name: CHANGELOG.md modifie ?
        if: ${{ !contains(github.event.pull_request.labels.*.name, 'skip-changelog') }}
        run: bash .ci/check-changelog.sh "origin/${{ github.base_ref }}"
WFEOF
  CREATED_FILES+=("./.github/workflows/changelog.yml")
  echo "   ./.github/workflows/changelog.yml - créé"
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
# CHANGELOG.md merge=union - fusionner en empilant plutôt qu'en conflitant
#
# Deux branches qui ajoutent chacune leur entrée sous [Non publié] écrivent
# au même endroit : git s'arrête et demande d'arbitrer. Or il n'y a rien à
# arbitrer - sur une liste d'ajouts, la bonne réponse est toujours « garder
# les deux ». Le vrai risque n'est pas le temps perdu, c'est qu'à force de
# résoudre un conflit qu'on sait faux, une entrée finisse par disparaître.
#
# merge=union dit à git que, pour ce fichier, fusionner veut dire empiler.
# Contrepartie assumée : ce pilote ne conflite jamais, donc deux réécritures
# de la même ligne s'empilent en silence. Sur une liste c'est rare et bénin ;
# sur du code ce serait du code dupliqué sans alerte - d'où la portée ciblée
# sur ce seul fichier.
#
# Le .gitattributes étant versionné, la règle s'applique à tous les clones
# sans configuration locale, contrairement à un pilote de fusion maison.
# ----------------------------------------------------------------------------
if [ "$WITH_DOCS" = true ]; then
  if ! grep -qxF 'CHANGELOG.md merge=union' ./.gitattributes; then
    echo 'CHANGELOG.md merge=union' >> ./.gitattributes
    ADDED_GITATTRIBUTES_ENTRIES+=("CHANGELOG.md merge=union")
    echo "   .gitattributes - CHANGELOG.md merge=union ajouté"
  fi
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
  echo "   ./.ci/check-changelog.sh - vérif CHANGELOG, lançable en local"
  if [ "$GITLAB" = true ]; then
    echo "   ./.gitlab/               - template MR (commité)"
    echo "   ./.gitlab-ci.yml         - job CI bloquant (commité)"
  else
    echo "   ./.github/               - template PR + job CI (commité)"
  fi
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
    # Un fichier préexistant qu'on a enrichi (owasp.md) doit entrer dans le
    # commit initial au même titre qu'un fichier créé.
    for s in ${SNAPSHOTS[@]+"${SNAPSHOTS[@]}"}; do
      TO_ADD+=("${s%%|*}")
    done
    if [ "${#ADDED_GITIGNORE_ENTRIES[@]}" -gt 0 ] && [ -f ./.gitignore ]; then
      TO_ADD+=("./.gitignore")
    fi
    if [ "${#ADDED_GITATTRIBUTES_ENTRIES[@]}" -gt 0 ] && [ -f ./.gitattributes ]; then
      TO_ADD+=("./.gitattributes")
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
