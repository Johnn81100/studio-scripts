#!/usr/bin/env bash
set -euo pipefail
# setup-studio.sh — Structure de base pour un nouveau projet Studio
# Usage : bash ~/Studio/studio-scripts/setup-studio.sh

# — Rollback —
CREATED_FILES=()
CREATED_DIRS=()
ADDED_GITIGNORE_ENTRIES=()
GIT_INITIALIZED=false

sed_inplace() {
  if [[ "$OSTYPE" == "darwin"* ]]; then
    sed -i '' "$1" "$2"
  else
    sed -i "$1" "$2"
  fi
}

rollback() {
  echo ""
  echo "❌ Erreur — rollback en cours..."
  # Entrées .gitignore d'abord (avant suppression du fichier)
  for entry in "${ADDED_GITIGNORE_ENTRIES[@]}"; do
    if [ -f ./.gitignore ]; then
      sed_inplace "\|$entry|d" ./.gitignore
      echo "   .gitignore — $entry retiré"
    fi
  done
  for f in "${CREATED_FILES[@]}"; do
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

trap rollback ERR

if [ "$PWD" = "$HOME" ] || [ "$PWD" = "/" ]; then
  echo "⚠️  Ne pas lancer depuis ~ ou / — navigue d'abord dans ton projet."
  exit 1
fi

PROJECT_NAME=$(basename "$PWD")

echo "🚀 Setup Studio — $PROJECT_NAME..."

# Dossiers
DESIGN_CREATED=false
if [ ! -d "./design" ]; then
  DESIGN_CREATED=true
fi

for dir in "./design/maquettes" "./design/exports" "./.claude"; do
  if [ ! -d "$dir" ]; then
    mkdir -p "$dir"
    CREATED_DIRS+=("$dir")
  fi
done

if [ "$DESIGN_CREATED" = true ]; then
  CREATED_DIRS+=("./design")
fi

# design/contexte.md
if [ ! -f ./design/contexte.md ]; then
  cat > ./design/contexte.md << EOF
# Contexte Design — $PROJECT_NAME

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
  echo "   ./design/contexte.md — créé"
else
  echo "   ./design/contexte.md — déjà présent, conservé"
fi

# .gitattributes
if [ ! -f ./.gitattributes ]; then
  echo '* text=auto eol=lf' > ./.gitattributes
  CREATED_FILES+=("./.gitattributes")
  echo "   .gitattributes — créé (eol=lf)"
fi

# .gitignore
if [ ! -f ./.gitignore ]; then
  touch ./.gitignore
  CREATED_FILES+=("./.gitignore")
fi

for entry in "design/maquettes/" "design/exports/" ".claude/"; do
  if ! grep -qF "$entry" ./.gitignore; then
    echo "$entry" >> ./.gitignore
    ADDED_GITIGNORE_ENTRIES+=("$entry")
    echo "   .gitignore — $entry ajouté"
  fi
done

# CLAUDE.md
if [ ! -f ./CLAUDE.md ]; then
  cat > ./CLAUDE.md << EOF
# CLAUDE.md — $PROJECT_NAME

Instructions pour Claude Code sur ce projet.

## Projet

[Description du projet]

## Commandes

\`\`\`bash
npm run dev
npm run build
\`\`\`

## Stack

- [Framework]
- [Autres dépendances clés]

## Architecture

\`\`\`
src/
└── ...
\`\`\`
EOF
  CREATED_FILES+=("./CLAUDE.md")
  echo "   ./CLAUDE.md — créé"
else
  echo "   ./CLAUDE.md — déjà présent, conservé"
fi

# .claude/settings.json
if [ ! -f ./.claude/settings.json ]; then
  echo '{}' > ./.claude/settings.json
  CREATED_FILES+=("./.claude/settings.json")
fi

echo ""
echo "✅ Structure prête :"
echo "   .gitattributes       — fins de ligne LF (commité)"
echo "   ./design/contexte.md — design system Alexis (commité)"
echo "   ./design/maquettes/  — maquettes HTML (ignorées par git)"
echo "   ./design/exports/    — exports (ignorés par git)"
echo "   ./CLAUDE.md          — instructions Claude Code (commité)"
echo "   ./.claude/           — config Claude Code (ignorée par git)"
echo ""

# Init git
if ! command -v git &> /dev/null; then
  echo "⚠️  git non trouvé — init ignoré"
else
  if [ ! -d ./.git ]; then
    git init
    GIT_INITIALIZED=true
    for f in "${CREATED_FILES[@]}"; do
      git add "$f"
    done
    git commit -m "init: structure Studio — $PROJECT_NAME"
    echo "   git — repo initialisé"
  else
    echo "   git — repo déjà existant, rien à faire"
  fi
fi

echo ""
echo "💡 Lance @Alexis pour commencer."
