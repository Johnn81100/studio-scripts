#!/bin/bash
# setup-studio.sh — Structure de base pour un nouveau projet Studio
# Usage : bash ~/Studio/studio-scripts/setup-studio.sh

set -e

echo "🚀 Setup Studio — création de la structure projet..."

mkdir -p ./design/maquettes
mkdir -p ./design/contexte
mkdir -p ./design/exports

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

echo "✅ Structure créée :"
echo "   ./design/maquettes/  — maquettes HTML"
echo "   ./design/contexte/   — contexte sessions"
echo "   ./design/exports/    — exports finaux"
echo "   ./design/contexte.md — design system Alexis"
echo ""
echo "💡 Lance @Alexis pour commencer."
