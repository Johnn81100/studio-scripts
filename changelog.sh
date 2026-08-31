#!/usr/bin/env bash
set -Eeuo pipefail
# ============================================================================
# changelog.sh - reconstruit CHANGELOG.md depuis l'historique git
#
# Usage : bash changelog.sh             # écrit CHANGELOG.md
#         bash changelog.sh --verifier  # compare sans écrire, sort 1 si périmé
#
# Déterministe : à historique égal, sortie identique. C'est ce qui permet au
# job CI de comparer le fichier commité à ce que produit l'historique.
#
# Aucun sed, aucune dépendance : git et awk suffisent, comme init-project.sh.
# ============================================================================

# Types de commit -> rubriques Keep a Changelog. L'ordre ici est l'ordre de
# sortie. Un type absent de cette table n'apparaît pas : un CHANGELOG
# exhaustif est un git log déguisé.
#
# `release:` est volontairement absent : les commits de bump de VERSION
# l'utilisent pour porter le tag sans apparaître dans le livrable. Ne pas
# l'ajouter ici - c'est son absence qui le rend utile.
RUBRIQUES=(
  "feat|Ajouté"
  "fix|Corrigé"
  "refactor|Modifié"
  "perf|Modifié"
  "docs|Documentation"
  "test|Interne"
  "ci|Interne"
  "chore|Interne"
)

# entrees TYPE [PLAGE] - les sujets de commit d'un type, en liste markdown.
#
# Le découpage se fait par index et non par expression régulière : les
# échappements de regex se perdent au fil des réécritures de fichier, et
# « type(portée)!: » se teste très bien sans.
entrees() {
  local type="$1" plage="${2:-}"
  if [ -n "$plage" ]; then
    git log --no-merges --pretty=format:'%s' "$plage" -- . ':(exclude)CHANGELOG.md'
  else
    git log --no-merges --pretty=format:'%s' -- . ':(exclude)CHANGELOG.md'
  fi | awk -v t="$type" '
    {
      i = index($0, ": ")
      if (i > 1) {
        tete = substr($0, 1, i - 1)
        p = index(tete, "(")
        if (p > 1) tete = substr(tete, 1, p - 1)
        if (substr(tete, length(tete)) == "!") tete = substr(tete, 1, length(tete) - 1)
        if (tete == t) print "- " substr($0, i + 2)
      }
    }'
}

# section PLAGE TITRE - un bloc de version, silencieux si rien à dire
section() {
  local plage="$1" titre="$2"
  local corps="" rubrique_courante="" type libelle bloc rubrique
  for rubrique in "${RUBRIQUES[@]}"; do
    type="${rubrique%%|*}"; libelle="${rubrique#*|}"
    bloc=$(entrees "$type" "$plage")
    [ -z "$bloc" ] && continue
    if [ "$libelle" != "$rubrique_courante" ]; then
      corps="$corps

### $libelle"
      rubrique_courante="$libelle"
    fi
    corps="$corps
$bloc"
  done
  [ -z "$corps" ] && return 0
  printf '\n## %s%s\n' "$titre" "$corps"
}

engendrer() {
  cat <<'ENTETE'
# Changelog

Les versions publiées de ce projet, et ce que chacune apporte.

Format basé sur [Keep a Changelog](https://keepachangelog.com/fr/1.1.0/),
versionnage selon [Semantic Versioning](https://semver.org/lang/fr/).

> Fichier engendré par `bash changelog.sh` depuis les messages de commit.
> Ne pas l'éditer à la main : la CI compare son contenu à l'historique.
>
> Seules les versions taguées y figurent. Le travail en cours se lit dans
> `git log` - l'y recopier obligerait à régénérer ce fichier à chaque
> commit, pour une information qui existe déjà.
ENTETE

  local tags=()
  while IFS= read -r t; do [ -n "$t" ] && tags+=("$t"); done < <(git tag --sort=-v:refname)

  if [ "${#tags[@]}" -eq 0 ]; then
    printf '\n_Aucune version publiée pour le moment._\n'
    return 0
  fi


  local i date plage
  for (( i = 0; i < ${#tags[@]}; i++ )); do
    date=$(git log -1 --format=%ad --date=short "${tags[$i]}")
    if [ $((i + 1)) -lt "${#tags[@]}" ]; then
      plage="${tags[$((i+1))]}..${tags[$i]}"
    else
      plage="${tags[$i]}"
    fi
    section "$plage" "[${tags[$i]#v}] - $date"
  done
}

if [ "${1:-}" = "--verifier" ]; then
  if [ ! -f CHANGELOG.md ]; then
    echo "⚠️  CHANGELOG.md absent - lancer : bash changelog.sh"
    exit 1
  fi
  if diff -q <(engendrer) CHANGELOG.md >/dev/null 2>&1; then
    echo "✅ CHANGELOG.md à jour."
  else
    echo "⚠️  CHANGELOG.md ne correspond plus à l'historique."
    echo "    Régénérer avec : bash changelog.sh"
    echo ""
    diff <(engendrer) CHANGELOG.md || true
    exit 1
  fi
else
  engendrer > CHANGELOG.md
  echo "✅ CHANGELOG.md engendré depuis $(git log --oneline | wc -l | tr -d ' ') commits."
fi
