#!/bin/bash
# setup-studio.sh — Structure de base pour un nouveau projet Studio
# Usage : bash ~/Studio/studio-scripts/setup-studio.sh

set -e

echo "🚀 Setup Studio — création de la structure projet..."

mkdir -p ./design/maquettes
mkdir -p ./design/exports

# Idempotent : ne pas écraser contexte.md s'il existe déjà
if [ ! -f ./design/contexte.md ]; then
  cat > ./design/contexte.md << 'EOF'
# Contexte Design — [Projet]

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
  echo "   ./design/contexte.md — créé"
else
  echo "   ./design/contexte.md — déjà présent, conservé"
fi

# .gitignore
if [ ! -f ./.gitignore ]; then
  touch ./.gitignore
fi

for entry in "design/maquettes/" "design/exports/" ".claude/"; do
  if ! grep -qF "$entry" ./.gitignore; then
    echo "$entry" >> ./.gitignore
    echo "   .gitignore — $entry ajouté"
  fi
done

# CLAUDE.md
if [ ! -f ./CLAUDE.md ]; then
  cat > ./CLAUDE.md << 'EOF'
# CLAUDE.md

Instructions pour Claude Code sur ce projet.

## Projet

[Description du projet]

## Commandes

```bash
npm run dev
npm run build
```

## Stack

- [Framework]
- [Autres dépendances clés]

## Architecture

```
src/
└── ...
```
EOF
  echo "   ./CLAUDE.md — créé"
else
  echo "   ./CLAUDE.md — déjà présent, conservé"
fi

# .claude/
mkdir -p ./.claude
if [ ! -f ./.claude/settings.json ]; then
  echo '{}' > ./.claude/settings.json
fi

echo "✅ Structure prête :"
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
    git add .gitignore design/contexte.md CLAUDE.md
    git commit -m "init: structure Studio"
    echo "   git — repo initialisé"
  else
    echo "   git — repo déjà existant, rien à faire"
  fi
fi

echo ""
echo "💡 Lance @Alexis pour commencer."
