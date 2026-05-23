#!/bin/bash
# setup-studio.sh — Structure de base pour un nouveau projet Studio
# Usage : bash ~/Studio/studio-scripts/setup-studio.sh

set -e

echo "🚀 Setup Studio — création de la structure projet..."

mkdir -p ./design/maquettes
mkdir -p ./design/contexte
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

# Ajouter design/maquettes/ au .gitignore s'il n'y est pas déjà
if [ ! -f ./.gitignore ]; then
  touch ./.gitignore
fi

if ! grep -qF "design/maquettes/" ./.gitignore; then
  echo "design/maquettes/" >> ./.gitignore
  echo "   .gitignore — design/maquettes/ ajouté"
else
  echo "   .gitignore — design/maquettes/ déjà présent"
fi

echo "✅ Structure prête :"
echo "   ./design/maquettes/  — maquettes HTML (ignorées par git)"
echo "   ./design/contexte/   — contexte sessions"
echo "   ./design/exports/    — exports finaux"
echo "   ./design/contexte.md — design system Alexis"
echo ""
echo "💡 Lance @Alexis pour commencer."
