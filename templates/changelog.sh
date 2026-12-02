#!/usr/bin/env bash
set -Eeuo pipefail
# ============================================================================
# changelog.sh - reconstruit CHANGELOG.md depuis l'historique git
#
# Usage : bash changelog.sh                      # écrit CHANGELOG.md
#         bash changelog.sh --verifier           # compare sans écrire, sort 1 si périmé
#         bash changelog.sh --titre "<sujet>"    # sort 1 si le sujet n'a pas de type connu
#         bash changelog.sh --plage <avant> <après>
#                                                # même contrôle, sur chaque commit de la plage
#
# Déterministe : à historique égal, sortie identique. C'est ce qui permet au
# job CI de comparer le fichier commité à ce que produit l'historique.
#
# Aucun sed, aucune dépendance : bash, git et awk suffisent.
# ============================================================================

# Types de commit -> rubriques Keep a Changelog. L'ordre ici est l'ordre de
# sortie. Un type absent de cette table n'apparaît pas : un CHANGELOG
# exhaustif est un git log déguisé.
#
# Seuls y entrent les types qui changent quelque chose pour qui utilise le
# projet, comme les rubriques de Keep a Changelog. Une PR de doc, de test ou
# de CI ne change rien pour lui : elle se lit dans git log. `security` alimente
# la rubrique Sécurité : une faille corrigée se signale à part, pas noyée
# dans les corrections.
RUBRIQUES=(
  "feat|Ajouté"
  "fix|Corrigé"
  "refactor|Modifié"
  "perf|Modifié"
  "security|Sécurité"
)

# Types reconnus mais tenus hors du CHANGELOG : --titre et --plage les
# acceptent. `release` porte les bumps de version, `init` le commit initial
# posé par init-project.
HORS_CHANGELOG=(release init docs test ci chore)

# Le découpage « type(portée)!: sujet », partagé par la génération et par le
# contrôle : deux copies de cette règle finiraient par ne plus reconnaître
# les mêmes sujets.
#
# Il se fait par index et non par expression régulière : les échappements de
# regex se perdent au fil des réécritures de fichier, et « type(portée)!: »
# se teste très bien sans.
TYPE_DE='
function type_de(s,   i, tete, p) {
  i = index(s, ": ")
  if (i <= 1) return ""
  tete = substr(s, 1, i - 1)
  p = index(tete, "(")
  if (p > 1) tete = substr(tete, 1, p - 1)
  if (substr(tete, length(tete)) == "!") tete = substr(tete, 1, length(tete) - 1)
  return tete
}'

# entrees TYPE [PLAGE] - les sujets de commit d'un type, en liste markdown.
entrees() {
  local type="$1" plage="${2:-}"
  if [ -n "$plage" ]; then
    git log --no-merges --pretty=format:'%s' "$plage" -- . ':(exclude)CHANGELOG.md'
  else
    git log --no-merges --pretty=format:'%s' -- . ':(exclude)CHANGELOG.md'
  fi | awk -v t="$type" "$TYPE_DE"'
    type_de($0) == t { print "- " substr($0, index($0, ": ") + 2) }'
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

# types_connus - les types acceptés, séparés par des espaces
types_connus() {
  local liste="" rubrique
  for rubrique in "${RUBRIQUES[@]}"; do liste="$liste ${rubrique%%|*}"; done
  printf '%s %s' "${liste# }" "${HORS_CHANGELOG[*]}"
}

# refuses - lit des sujets sur l'entrée, imprime ceux qui n'ont pas de type
# connu ou dont le sujet est vide. Sort 1 s'il y en a au moins un.
refuses() {
  awk -v connus="$(types_connus)" "$TYPE_DE"'
    BEGIN { n = split(connus, liste, " "); for (k = 1; k <= n; k++) ok[liste[k]] = 1 }
    {
      t = type_de($0)
      sujet = (t == "") ? "" : substr($0, index($0, ": ") + 2)
      gsub(/^[ \t]+|[ \t]+$/, "", sujet)
      if (!(t in ok) || sujet == "") {
        print "   " ($0 == "" ? "(titre vide)" : $0)
        mauvais++
      }
    }
    END { exit (mauvais > 0) }'
}

rappel_format() {
  echo "    Format attendu : type: sujet, ou type(portée)!: sujet"
  echo "    Types reconnus : $(types_connus)"
  echo "    Un type inconnu ne casse rien, mais la ligne disparaît du CHANGELOG."
}

case "${1:-}" in
  "")
    engendrer > CHANGELOG.md
    echo "✅ CHANGELOG.md engendré depuis $(git log --oneline | wc -l | tr -d ' ') commits."
    ;;
  --verifier)
    if [ ! -f CHANGELOG.md ]; then
      echo "⚠️  CHANGELOG.md absent - lancer : bash changelog.sh"
      exit 1
    fi
    # Les \r sont retirés avant de comparer : sous Windows avec
    # core.autocrlf=true, le fichier du disque est en CRLF alors que l'index,
    # et donc ce que la CI compare, est en LF. Le contenu est le même ; seule
    # la copie de travail diffère, et elle ne doit pas faire mentir l'alerte.
    if diff -q <(engendrer) <(tr -d '\r' < CHANGELOG.md) >/dev/null 2>&1; then
      echo "✅ CHANGELOG.md à jour."
    else
      echo "⚠️  CHANGELOG.md ne correspond plus à l'historique."
      echo "    Régénérer avec : bash changelog.sh"
      echo ""
      diff <(engendrer) <(tr -d '\r' < CHANGELOG.md) || true
      exit 1
    fi
    ;;
  --titre)
    [ "$#" -eq 2 ] || { echo "usage : bash changelog.sh --titre \"<sujet>\""; exit 2; }
    if sortie=$(printf '%s\n' "$2" | refuses); then
      echo "✅ Titre reconnu : $2"
    else
      echo "❌ Titre sans type reconnu :"
      echo "$sortie"
      rappel_format
      exit 1
    fi
    ;;
  --plage)
    [ "$#" -eq 3 ] || { echo "usage : bash changelog.sh --plage <avant> <après>"; exit 2; }
    avant="$2"; apres="$3"
    # Un SHA nul (première poussée d'une branche) ou absent du clone (après un
    # force-push) ne délimite rien : on ne contrôle alors que le dernier commit.
    if [ -z "${avant//0/}" ] || ! git cat-file -e "$avant^{commit}" 2>/dev/null; then
      sujets=$(git log -1 --no-merges --format=%s "$apres")
    else
      sujets=$(git log --no-merges --format=%s "$avant..$apres")
    fi
    if [ -z "$sujets" ]; then
      echo "✅ Aucun commit à contrôler."
    elif sortie=$(printf '%s\n' "$sujets" | refuses); then
      echo "✅ $(printf '%s\n' "$sujets" | wc -l | tr -d ' ') commit(s), tous avec un type reconnu."
    else
      echo "❌ Commits sans type reconnu :"
      echo "$sortie"
      rappel_format
      exit 1
    fi
    ;;
  *)
    echo "Option inconnue : $1"
    echo "usage : bash changelog.sh [--verifier | --titre \"<sujet>\" | --plage <avant> <après>]"
    exit 2
    ;;
esac
