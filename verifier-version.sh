#!/usr/bin/env bash
set -Eeuo pipefail
# ============================================================================
# verifier-version.sh - VERSION du script et tags git doivent concorder
#
# Sans ce contrôle, on peut taguer v1.1.0 en laissant VERSION="1.0.0" : les
# projets générés mentiraient alors sur la version qui les a créés, et cette
# mention est justement leur seul lien vers leur origine.
#
# Deux règles, pas une :
#   - commit tagué -> VERSION doit être EXACTEMENT ce tag
#   - sinon        -> VERSION doit être >= au dernier tag, jamais en retard
#
# La seconde autorise la seule séquence de travail viable : bump de VERSION,
# commit, puis pose du tag. Exiger l'égalité en permanence l'interdirait.
# ============================================================================

VERSION=$(awk -F'"' '/^VERSION=/ { print $2; exit }' init-project.sh)
if [ -z "$VERSION" ]; then
  echo "⚠️  VERSION introuvable dans init-project.sh"
  exit 1
fi

dernier=$(git tag --sort=-v:refname | head -1)
if [ -z "$dernier" ]; then
  echo "ℹ️  Aucun tag dans le dépôt - VERSION=$VERSION, rien à comparer."
  exit 0
fi

# Un commit peut porter plusieurs tags ; on prend le plus élevé.
tag_ici=$(git tag --points-at HEAD --sort=-v:refname | head -1)
if [ -n "$tag_ici" ]; then
  if [ "$VERSION" = "${tag_ici#v}" ]; then
    echo "✅ Commit tagué $tag_ici, VERSION=$VERSION - concordantes."
    exit 0
  fi
  echo "⚠️  Le commit porte le tag $tag_ici, mais VERSION=$VERSION."
  echo "    Aligner VERSION dans init-project.sh, ou déplacer le tag."
  exit 1
fi

# Comparaison numérique champ par champ, en awk : sort -V est une extension
# GNU, absente de macOS, et ce dépôt s'interdit ce genre de dépendance.
if awk -v a="$VERSION" -v b="${dernier#v}" '
  BEGIN {
    na = split(a, x, "."); nb = split(b, y, ".")
    for (i = 1; i <= 3; i++) {
      va = (i <= na ? x[i] + 0 : 0)
      vb = (i <= nb ? y[i] + 0 : 0)
      if (va > vb) exit 0
      if (va < vb) exit 1
    }
    exit 0
  }'; then
  echo "✅ VERSION=$VERSION, dernier tag $dernier - cohérent."
else
  echo "⚠️  VERSION=$VERSION est en retard sur le dernier tag $dernier."
  echo "    Mettre à jour VERSION dans init-project.sh."
  exit 1
fi
