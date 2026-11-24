#!/usr/bin/env bash
set -Eeuo pipefail
# Vérifie la réponse à la question « Décision structurante » du template PR/MR.
#
# Usage : PR_BODY="<description de la PR>" bash .ci/check-adr.sh <base>
#   base = branche cible (GitHub) ou base de fusion (GitLab)
#
# En local, avant de pousser :
#   PR_BODY="$(cat description.md)" bash .ci/check-adr.sh main
#
# Trois cas :
#   « Oui » coché  -> la PR doit ajouter un fichier docs/adr/NNNN-*.md
#   « Non » coché  -> passe, sauf si le diff touche une dépendance, le schéma
#                     de données ou crée un module (label adr-non-structurant
#                     pour lever un faux positif, passé dans PR_LABELS)
#   aucune case, ou les deux -> échec : la question n'a pas de réponse
#
# Limite assumée : un « Non » coché à tort passe quand aucun de ces signaux
# n'apparaît. La relecture rattrape ce qui reste.

BASE="${1:?usage: check-adr.sh <base>}"
BODY="${PR_BODY:-}"

# Sans docs/adr/, le projet n'utilise pas les ADR : rien à exiger.
if [ ! -d docs/adr ]; then
  echo "ℹ️  docs/adr/ absent - vérification ignorée."
  exit 0
fi

# Les motifs sont ancrés en début de ligne seulement : un \r final, laissé
# par une description éditée sous Windows, ne les gêne pas.
oui=false
non=false
if printf '%s\n' "$BODY" | grep -qE '^[[:space:]]*- \[[xX]\] Oui'; then oui=true; fi
if printf '%s\n' "$BODY" | grep -qE '^[[:space:]]*- \[[xX]\] Non'; then non=true; fi

if [ "$oui" = "$non" ]; then
  echo "❌ Question « Décision structurante » sans réponse claire."
  echo "   Coche une seule case dans la description : Oui ou Non."
  exit 1
fi

BASE_SHA=$(git merge-base "$BASE" HEAD)

if [ "$non" = true ]; then
  # Un « Non » se croit sur parole, sauf face à trois signaux visibles dans
  # le diff. Ils ne prouvent pas qu'une décision a été prise : ils obligent
  # à le dire. Un faux positif (montée de version d'une dépendance, par
  # exemple) se lève avec le label adr-non-structurant.
  if printf '%s\n' "${PR_LABELS:-}" | tr ',' '\n' | grep -qx 'adr-non-structurant'; then
    echo "✅ « Non » confirmé par le label adr-non-structurant."
    exit 0
  fi

  signaux=""

  # Les motifs par défaut couvrent les stacks courantes : le projet n'a pas
  # à avoir choisi la sienne au moment du scaffold. .ci/adr-signaux.txt en
  # ajoute, une ligne par motif, sans toucher à ce script :
  #   dependance <regex>   schema <regex>   module <dossier racine>
  DEP_RE='(^|/)(package\.json|deno\.jsonc?|pubspec\.yaml|composer\.json|requirements[^/]*\.txt|pyproject\.toml|Pipfile|setup\.py|go\.mod|Cargo\.toml|pom\.xml|build\.gradle(\.kts)?|libs\.versions\.toml|Gemfile|[^/]+\.gemspec|mix\.exs|Podfile|Package\.swift|[^/]+\.csproj)$'
  SCH_RE='(^|/)migrations?/|(^|/)migrate/|(^|/)alembic/versions/|(^|/)db/changelog/|(^|/)schema\.prisma$|\.sql$'
  MOD_RACINES='src lib app apps packages modules'
  if [ -f .ci/adr-signaux.txt ]; then
    while read -r type motif _; do
      # Un type sans motif ajouterait une alternative vide, qui accepte tout.
      if [ -z "$motif" ] && [ -n "$type" ] && [ "${type#\#}" = "$type" ]; then
        echo "⚠️  .ci/adr-signaux.txt : « $type » sans motif, ligne ignorée."
        continue
      fi
      case "$type" in
        dependance) DEP_RE="$DEP_RE|$motif" ;;
        schema)     SCH_RE="$SCH_RE|$motif" ;;
        module)     MOD_RACINES="$MOD_RACINES $motif" ;;
        ''|'#'*)    ;;
        *) echo "⚠️  .ci/adr-signaux.txt : type inconnu « $type », ligne ignorée." ;;
      esac
    done < <(tr -d '\r' < .ci/adr-signaux.txt)
  fi
  racines_re="^($(printf '%s' "$MOD_RACINES" | tr -s ' ' '|'))$"

  # 1. Une dépendance externe : un manifeste modifié. Les fichiers de verrou
  #    sont exclus, ils bougent à la moindre réinstallation.
  deps=$(git diff --name-only "$BASE_SHA" HEAD | grep -E "$DEP_RE" || true)
  if [ -n "$deps" ]; then signaux="$signaux  dépendances :$(printf ' %s' $deps)"$'\n'; fi

  # 2. Le schéma de données : une migration ou un schéma ajouté ou modifié.
  migr=$(git diff --name-only "$BASE_SHA" HEAD | grep -E "$SCH_RE" || true)
  if [ -n "$migr" ]; then signaux="$signaux  schéma de données :$(printf ' %s' $migr)"$'\n'; fi

  # 3. Un nouveau module : un dossier qui n'existait pas sous une racine
  #    de MOD_RACINES (src/, lib/, app/, apps/, packages/, modules/...). Un fichier ajouté dans un module
  #    existant n'en est pas un.
  modules=""
  for d in $(git diff --name-only --diff-filter=A "$BASE_SHA" HEAD \
      | awk -F/ -v r="$racines_re" 'NF > 2 && $1 ~ r { print $1 "/" $2 }' \
      | sort -u); do
    if ! git cat-file -e "$BASE_SHA:$d" 2>/dev/null; then modules="$modules $d"; fi
  done
  if [ -n "$modules" ]; then signaux="$signaux  nouveau module :$modules"$'\n'; fi

  if [ -z "$signaux" ]; then
    echo "✅ Pas de décision structurante déclarée."
    exit 0
  fi

  echo "❌ « Non » coché, mais le diff montre un signal de décision structurante :"
  printf '%s' "$signaux"
  echo "   Si c'en est une : coche « Oui » et ajoute l'ADR."
  echo "   Sinon : pose le label adr-non-structurant."
  exit 1
fi

# Seuls les ajouts comptent : modifier un ADR existant n'en écrit pas un
# nouveau, et un ADR ne se modifie pas. 0000-template.md est exclu.
nouveaux=$(git diff --name-only --diff-filter=A "$BASE_SHA" HEAD \
  | grep -E '^docs/adr/[0-9]{4}-.+\.md$' | grep -v '^docs/adr/0000-' || true)

if [ -n "$nouveaux" ]; then
  echo "✅ Décision structurante tracée :"
  printf '   %s\n' $nouveaux
else
  echo "❌ « Oui » coché, mais aucun nouvel ADR dans la PR."
  echo "   bash docs/adr/nouvel-adr.sh \"titre de la décision\", puis remplir ses sections."
  exit 1
fi
