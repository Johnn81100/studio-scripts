#!/usr/bin/env bash
# ============================================================================
# test-init-project.sh - suite de tests pour init-project.sh
#
# Usage : ./test-init-project.sh /chemin/vers/init-project.sh
#
# Chaque test part d'un dossier neuf sous /tmp. Aucun effet sur tes projets.
# ============================================================================

# shellcheck disable=SC2015,SC2016
#
# SC2015 - « A && B || C n'est pas un if-then-else ». Exact dans le cas
#   général : si B échoue, C part alors que A était vrai. Ici B vaut toujours
#   `ok` ou `ko`, deux fonctions qui se terminent par un echo et ne peuvent
#   donc pas échouer. Soixante remarques sans objet, qui noyaient de vraies
#   trouvailles - dont un appel à sed passé inaperçu dans ce fichier.
#
#   Contrepartie assumée : un futur `commande_qui_peut_echouer && ok || ko`
#   serait un vrai piège, et il ne sera plus signalé. Écrire les assertions
#   avec une condition qui ne fait rien d'autre que tester.
#
# SC2016 - « les expressions ne s'étendent pas dans des quotes simples ».
#   C'est le but : ce sont des motifs grep qui doivent rester littéraux.

SCRIPT="${1:-}"
[ -f "$SCRIPT" ] || { echo "Usage: $0 /chemin/vers/init-project.sh"; exit 1; }
SCRIPT=$(cd "$(dirname "$SCRIPT")" && pwd)/$(basename "$SCRIPT")

BASE=$(mktemp -d)
PASS=0; FAIL=0

ok()   { PASS=$((PASS+1)); echo "  ✓ $1"; }
ko()   { FAIL=$((FAIL+1)); echo "  ✗ $1"; }
check(){ if [ "$2" = "$3" ]; then ok "$1"; else ko "$1 (attendu: $3 / obtenu: $2)"; fi; }

# reecrire FICHIER PROGRAMME_AWK - remplace le contenu d'un fichier.
#
# En awk et non en `sed -i`, pour la raison même que cette suite fait
# respecter au script : l'option -i de sed exige un argument sur BSD (macOS)
# et n'en accepte pas sur GNU. La suite s'appliquait une règle qu'elle
# imposait au script - la CI macOS l'a rattrapée.
reecrire() {
  local f="$1" prog="$2" tmp
  tmp=$(mktemp)
  awk "$prog" "$f" > "$tmp" && mv "$tmp" "$f"
}

# Dossier de projet neuf, sans identité git héritée sauf demande explicite
fresh() {
  local d="$BASE/$1"
  rm -rf "$d"; mkdir -p "$d"; cd "$d" || exit 1
}

export GIT_AUTHOR_NAME="Test" GIT_AUTHOR_EMAIL="t@t.t"
export GIT_COMMITTER_NAME="Test" GIT_COMMITTER_EMAIL="t@t.t"

echo "════════════════════════════════════════════════════════"
echo " 1. ANALYSE STATIQUE"
echo "════════════════════════════════════════════════════════"
bash -n "$SCRIPT" 2>/dev/null && ok "syntaxe bash valide" || ko "syntaxe bash"
if command -v shellcheck >/dev/null 2>&1; then
  shellcheck "$SCRIPT" >/dev/null 2>&1 && ok "shellcheck sans avertissement" || ko "shellcheck"
else
  echo "  – shellcheck non installé, test sauté"
fi
grep -q 'set -Eeuo pipefail' "$SCRIPT" && ok "set -Eeuo pipefail présent" || ko "flags set manquants"
# La portabilité annoncée repose sur l'absence de sed : son option -i n'a pas
# la même syntaxe sur BSD (macOS) et GNU. La règle vaut pour les trois
# fichiers du dépôt, pas seulement pour le script - un appel avait réussi à
# se glisser dans cette suite sans être vu, précisément parce qu'elle ne
# regardait que init-project.sh.
#
# La ligne de contrôle contient forcément le mot cherché : elle s'exempte
# par un marqueur explicite, plutôt que par une acrobatie de motif qui
# serait illisible et fragile.
DEPOT=$(dirname "$SCRIPT")
fautifs=""
for f in "$SCRIPT" "$DEPOT/test-init-project.sh" "$DEPOT/changelog.sh"; do
  [ -f "$f" ] || continue
  if grep -nE '^[^#]*\bsed\b' "$f" | grep -qv 'exempt-portabilite'; then   # exempt-portabilite
    fautifs="$fautifs $(basename "$f")"
  fi
done
[ -z "$fautifs" ] && ok "aucun appel à sed dans les trois scripts" || ko "appel à sed :$fautifs (portabilité BSD/GNU rompue)"   # exempt-portabilite
grep -qE '^trap .*rollback.*ERR' "$SCRIPT" && ok "trap ERR déclaré" || ko "trap ERR absent"
grep -qF 'rollback $LINENO "$BASH_COMMAND"' "$SCRIPT" && ok "trap ERR transmet ligne et commande" || ko "trap ERR sans diagnostic de cause"

echo ""
echo "════════════════════════════════════════════════════════"
echo " 1bis. MODÈLES ET RÉSOLUTION DE CHEMIN"
echo "════════════════════════════════════════════════════════"

SCRIPT_ABS=$(cd -P "$(dirname "$SCRIPT")" && pwd)/$(basename "$SCRIPT")
[ -d "$(dirname "$SCRIPT_ABS")/templates" ] && ok "templates/ présent à côté du script" || ko "templates/ manquant"

# Chemin du modèle = chemin généré. C'est ce qui rend l'arborescence lisible
# sans table de correspondance : templates/docs/architecture.md produit
# docs/architecture.md. Les fragments owasp-*.md sont l'exception assumée,
# assemblés en un seul fichier, mais rangés là où ce fichier atterrit.
TPL_DIR="$(dirname "$SCRIPT_ABS")/templates"
manquants=0; decales=0
while read -r tpl dst; do
  [ -f "$TPL_DIR/$tpl" ] || manquants=$((manquants+1))
  [ "$tpl" = "${dst#./}" ] || decales=$((decales+1))
# Découpage en awk et non en sed : la règle que ce fichier fait respecter au
# script vaut aussi pour lui. Le séparateur est le guillemet, ce qui donne
# le modèle en $2 et la destination en $3.
done < <(grep -oE 'rendre "\$TEMPLATES/[^"]+" \.[^ ]+' "$SCRIPT_ABS" \
         | awk -F'"' '{ print substr($2, length("$TEMPLATES/") + 1), substr($3, 2) }')
check "chaque appel rendre a son modèle" "$manquants" "0"
check "chemin du modèle = chemin généré" "$decales" "0"

# Le script copié seul doit refuser de tourner, et ne rien créer : sans ce
# garde-fou l'absence de modèles se solderait par un rollback en cours de
# route, pour une erreur d'installation et non d'exécution.
fresh tpl-absents
cp "$SCRIPT_ABS" ./copie-seule.sh
out=$(bash ./copie-seule.sh 2>&1); rc=$?
check "modèles absents : code retour 1" "$rc" "1"
echo "$out" | grep -q "Modèles introuvables" && ok "modèles absents : message explicite" || ko "message absent"
[ ! -d design ] && ok "modèles absents : rien créé" || ko "des fichiers ont été créés"

# Appel via un lien symbolique : BASH_SOURCE donne le chemin du lien, pas la
# cible. Sans la boucle de résolution, templates/ serait cherché à côté du
# lien. Sauté là où le système ne crée pas de vrai lien (Windows sans droits).
fresh tpl-symlink
mkdir -p bin
if ln -s "$SCRIPT_ABS" bin/lien 2>/dev/null && [ -L bin/lien ]; then
  bash bin/lien >/dev/null 2>&1
  [ -f design/contexte.md ] && ok "appel par symlink : modèles résolus" || ko "symlink : modèles introuvables"
else
  echo "  – liens symboliques indisponibles, test sauté"
fi

echo ""
echo "════════════════════════════════════════════════════════"
echo " 2. OPTIONS"
echo "════════════════════════════════════════════════════════"

fresh opt-defaut && bash "$SCRIPT" >/dev/null 2>&1
[ -f docs/architecture.md ] && ok "défaut : docs/ créé" || ko "défaut : docs/ manquant"
grep -q "Top 10:2025" docs/security/owasp.md && ok "défaut : variante web" || ko "défaut : mauvaise variante"

fresh opt-mobile && bash "$SCRIPT" --mobile >/dev/null 2>&1
grep -q "Mobile Top 10" docs/security/owasp.md && ok "--mobile : variante mobile" || ko "--mobile : mauvaise variante"

fresh opt-nodocs && bash "$SCRIPT" --no-docs >/dev/null 2>&1
[ ! -d docs ] && ok "--no-docs : aucun docs/" || ko "--no-docs : docs/ créé quand même"
[ -d design/maquettes ] && ok "--no-docs : design/ créé quand même" || ko "--no-docs : design/ manquant"
[ ! -d design/exports ] && ok "design/exports/ supprimé du script" || ko "design/exports/ encore créé"
[ ! -f CHANGELOG.md ] && ok "--no-docs : aucun CHANGELOG.md" || ko "--no-docs : CHANGELOG.md créé quand même"

fresh opt-combo && bash "$SCRIPT" --mobile --no-docs >/dev/null 2>&1
fresh opt-combo-msg; out=$(bash "$SCRIPT" --mobile --no-docs 2>&1)
echo "$out" | grep -q -- "--mobile ignoré" && ok "--mobile --no-docs : ignoré signalé" || ko "combinaison sans objet non signalée"
fresh opt-nodocs-msg; out=$(bash "$SCRIPT" --no-docs 2>&1)
echo "$out" | grep -q -- "--mobile ignoré" && ko "avertissement à tort sur --no-docs seul" || ok "--no-docs seul : aucun avertissement"
[ ! -d docs ] && ok "--mobile --no-docs : combinaison acceptée" || ko "combinaison refusée"

fresh opt-inverse && bash "$SCRIPT" --no-docs --mobile >/dev/null 2>&1
[ ! -d docs ] && ok "ordre des options indifférent" || ko "ordre des options significatif"

fresh opt-inconnue
out=$(bash "$SCRIPT" --nawak 2>&1); rc=$?
check "option inconnue : code retour 1" "$rc" "1"
echo "$out" | grep -q "Option inconnue" && ok "option inconnue : message clair" || ko "message absent"
[ ! -d design ] && ok "option inconnue : rien créé" || ko "option inconnue : fichiers créés"

echo ""
echo "════════════════════════════════════════════════════════"
echo " 3. GARDE-FOUS"
echo "════════════════════════════════════════════════════════"

out=$(cd "$HOME" && bash "$SCRIPT" 2>&1); rc=$?
check "refus depuis \$HOME" "$rc" "1"
out=$(cd / && bash "$SCRIPT" 2>&1); rc=$?
check "refus depuis /" "$rc" "1"

echo ""
echo "════════════════════════════════════════════════════════"
echo " 4. IDEMPOTENCE"
echo "════════════════════════════════════════════════════════"

fresh idem && bash "$SCRIPT" >/dev/null 2>&1
echo "MODIFIÉ PAR L'UTILISATEUR" >> docs/architecture.md
echo "note perso" >> design/contexte.md
echo "## [1.0.0] - $(date +%Y-%m-%d)" >> CHANGELOG.md
bash "$SCRIPT" >/dev/null 2>&1
grep -q "MODIFIÉ PAR L'UTILISATEUR" docs/architecture.md && ok "2e run : architecture.md non écrasé" || ko "architecture.md écrasé"
grep -q "note perso" design/contexte.md && ok "2e run : contexte.md non écrasé" || ko "contexte.md écrasé"
grep -q '\[1.0.0\]' CHANGELOG.md && ok "2e run : CHANGELOG.md non écrasé" || ko "CHANGELOG.md écrasé"
check "2e run : pas de doublon .gitignore" "$(wc -l < .gitignore | tr -d ' ')" "3"

fresh idem-variante && bash "$SCRIPT" >/dev/null 2>&1
bash "$SCRIPT" --mobile >/dev/null 2>&1
grep -q "Top 10:2025" docs/security/owasp.md && ok "relance --mobile : checklist web conservée" || ko "owasp.md écrasé par la variante"
grep -q "Mobile Top 10" docs/security/owasp.md && ok "relance --mobile : checklist mobile ajoutée" || ko "mobile non ajouté sur fichier existant"

echo ""
echo "════════════════════════════════════════════════════════"
echo " 5. CONTEXTE PRÉEXISTANT"
echo "════════════════════════════════════════════════════════"

fresh pre-design && mkdir -p design && echo "garder" > design/perso.txt
bash "$SCRIPT" >/dev/null 2>&1
[ -f design/perso.txt ] && ok "design/ préexistant : contenu préservé" || ko "contenu de design/ perdu"

fresh pre-docs && mkdir -p docs && echo "garder" > docs/perso.md
bash "$SCRIPT" >/dev/null 2>&1
[ -f docs/perso.md ] && ok "docs/ préexistant : contenu préservé" || ko "contenu de docs/ perdu"

fresh pre-gitignore && printf 'node_modules/\n*.log\n' > .gitignore
bash "$SCRIPT" >/dev/null 2>&1
grep -qx 'node_modules/' .gitignore && ok ".gitignore préexistant : lignes conservées" || ko "lignes perdues"
check ".gitignore : 3 entrées ajoutées" "$(wc -l < .gitignore | tr -d ' ')" "5"

fresh pre-claude-ignore && printf '.claude/\n' > .gitignore
bash "$SCRIPT" >/dev/null 2>&1
grep -qx '.claude/settings.local.json' .gitignore && ok "grep -x : pas de faux positif sur .claude/" || ko "entrée non ajoutée (bug -x)"
[ -d .git ] && ok ".gitignore couvrant un fichier créé : pas de rollback" || ko "rollback déclenché (git add sur chemin ignoré)"
git ls-files | grep -q '.claude/settings.json' && ko "fichier ignoré commité de force" || ok "fichier ignoré écarté du commit"

fresh pre-claude-dir && mkdir -p .claude/skills && echo "skill" > .claude/skills/test.md
bash "$SCRIPT" >/dev/null 2>&1
[ -f .claude/skills/test.md ] && ok ".claude/ préexistant : skills préservés" || ko "skills perdus"
git ls-files | grep -q '.claude/skills/test.md' && ko "skills préexistants commités (add non ciblé)" || ok "skills préexistants laissés non suivis"
git check-ignore -q .claude/skills/test.md && ko "skills ignorés par git (mauvais)" || ok "skills non ignorés, prêts à être ajoutés"

fresh pre-git && git init -q . && echo x > fichier.txt && git add . && git commit -qm "existant"
bash "$SCRIPT" >/dev/null 2>&1
check "repo existant : pas de nouveau commit" "$(git rev-list --count HEAD)" "1"

echo ""
echo "════════════════════════════════════════════════════════"
echo " 6. ROLLBACK"
echo "════════════════════════════════════════════════════════"

# Échec provoqué : git présent mais aucune identité configurable
fail_run() {
  # user.useConfigOnly=true interdit à git de *deviner* une identité à partir
  # du système. Sans lui, l'échec dépendait de l'implémentation : Linux et
  # Git Bash refusent de commiter, macOS déduit une identité et commite -
  # donc pas d'erreur, pas de rollback, et huit tests qui tombent.
  # Injection par variables d'environnement (git >= 2.31) : aucun fichier de
  # config à écrire, et HOME=/nonexistent reste sans effet de bord.
  env -u GIT_AUTHOR_NAME -u GIT_AUTHOR_EMAIL \
      -u GIT_COMMITTER_NAME -u GIT_COMMITTER_EMAIL \
      GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
      GIT_CONFIG_COUNT=1 \
      GIT_CONFIG_KEY_0=user.useConfigOnly GIT_CONFIG_VALUE_0=true \
      HOME=/nonexistent bash "$SCRIPT" "$@" >/dev/null 2>&1
}

fresh rb-vierge && fail_run
[ ! -d design ] && ok "rollback : design/ supprimé" || ko "design/ subsiste"
[ ! -d docs ]   && ok "rollback : docs/ supprimé"   || ko "docs/ subsiste"
[ ! -d .claude ]&& ok "rollback : .claude/ supprimé"|| ko ".claude/ subsiste"
[ ! -d .git ]   && ok "rollback : .git supprimé"    || ko ".git subsiste"
[ ! -f .gitignore ] && ok "rollback : .gitignore supprimé" || ko ".gitignore subsiste"

fresh rb-pre-gitignore && printf 'node_modules/\n.claude/\n' > .gitignore
before=$(cat .gitignore); fail_run
check "rollback : .gitignore restauré à l'identique" "$(cat .gitignore)" "$before"

fresh rb-pre-docs && mkdir -p docs && echo "garder" > docs/perso.md
fail_run
[ -f docs/perso.md ] && ok "rollback : docs/ préexistant intact" || ko "docs/ préexistant détruit"
[ ! -d docs/adr ] && ok "rollback : docs/adr/ nettoyé" || ko "docs/adr/ subsiste"

fresh rb-nodocs && fail_run --no-docs
[ ! -d design ] && ok "rollback --no-docs : cohérent" || ko "rollback --no-docs incomplet"

echo ""
echo "════════════════════════════════════════════════════════"
echo " 7. CARACTÈRES SPÉCIAUX DANS LE NOM DU PROJET"
echo "════════════════════════════════════════════════════════"

fresh "mon projet espace" && bash "$SCRIPT" >/dev/null 2>&1
grep -q "mon projet espace" docs/README.md && ok "nom avec espaces" || ko "nom avec espaces cassé"

fresh "projet-accentué-é" && bash "$SCRIPT" >/dev/null 2>&1
grep -q "projet-accentué-é" docs/README.md && ok "nom avec accents" || ko "nom avec accents cassé"

fresh "projet'apostrophe" && bash "$SCRIPT" >/dev/null 2>&1
[ -f docs/README.md ] && ok "nom avec apostrophe" || ko "nom avec apostrophe cassé"

# L'esperluette est le cas qui distingue une substitution littérale d'un
# gsub awk : dans un remplacement, & désigne le motif trouvé. Un rendu
# naïf produirait « client {{PROJET}} co ».
fresh "client & co" && bash "$SCRIPT" >/dev/null 2>&1
head -1 design/contexte.md | grep -qxF '# Contexte Design - client & co' \
  && ok "nom avec esperluette : substitution littérale" || ko "esperluette : substitution corrompue"

echo ""
echo "════════════════════════════════════════════════════════"
echo " 8. CONTENU GÉNÉRÉ"
echo "════════════════════════════════════════════════════════"

fresh contenu && bash "$SCRIPT" >/dev/null 2>&1
check "docs/ : 6 fichiers" "$(find docs -type f | wc -l | tr -d ' ')" "6"
[ -d brief ] && ok "brief/ créé" || ko "brief/ manquant"
[ -f brief/README.md ] && ok "brief/README.md créé" || ko "brief/README.md manquant"
grep -q "^## 1. Fiabilité" docs/architecture.md && ok "5 piliers : présents" || ko "piliers manquants"
check "5 piliers exactement" "$(grep -c '^## [0-9]\.' docs/architecture.md)" "5"
check "OWASP : 10 lignes de tableau" "$(grep -c '^| A[0-9]' docs/security/owasp.md)" "10"
grep -q "Keep a Changelog" CHANGELOG.md && ok "CHANGELOG.md : format Keep a Changelog" || ko "CHANGELOG.md : format absent"
grep -q "\[Non publié\]" CHANGELOG.md && ok "CHANGELOG.md : section Non publié" || ko "CHANGELOG.md : section manquante"
grep -q "0001-utiliser-les-adr.md" docs/adr/README.md && ok "index ADR : lien vers 0001" || ko "index ADR incomplet"
# Les dossiers en point sont invisibles à un `ls` : leur raison d'être doit
# être écrite quelque part dans le projet, pas seulement dans la sortie du
# script, qui disparaît au premier scroll.
grep -q '`.ci/`' docs/README.md && ok "docs/README.md explique .ci/" || ko ".ci/ non documenté dans le projet généré"
grep -q 'skip-changelog' docs/README.md && ok "docs/README.md donne l'échappatoire skip-changelog" || ko "skip-changelog non documenté"
grep -q "$(date +%Y-%m-%d)" docs/architecture.md && ok "date du jour injectée" || ko "date absente"
grep -q "NNNN - Titre" docs/adr/0000-template.md && ok "template ADR non substitué" || ko "template ADR altéré"
! grep -qE 'npm|bun|yarn|tailwind|src/' docs/*.md design/*.md && ok "aucune techno codée en dur" || ko "techno codée en dur"
printf '%s' "$(cat .gitattributes)" | grep -q 'eol=lf' && ok ".gitattributes : eol=lf" || ko ".gitattributes incorrect"
! grep -rlP '\r' docs design 2>/dev/null | grep -q . && ok "fichiers générés en LF" || ko "CRLF détecté"

echo ""
echo "════════════════════════════════════════════════════════"
echo " 9. GIT"
echo "════════════════════════════════════════════════════════"

fresh git-commit && bash "$SCRIPT" >/dev/null 2>&1
check "commit initial : 15 fichiers" "$(git ls-files | wc -l | tr -d ' ')" "15"
git ls-files | grep -qx 'design/maquettes/.gitkeep' && ok "design/maquettes/ commité via .gitkeep" || ko ".gitkeep absent du commit"
git ls-files | grep -q '.claude/settings.json' && ok "settings.json commité" || ko "settings.json non commité"
git ls-files | grep -qx 'CHANGELOG.md' && ok "CHANGELOG.md commité" || ko "CHANGELOG.md non commité"
echo '{}' > .claude/settings.local.json
git check-ignore -q .claude/settings.local.json && ok "settings.local.json ignoré" || ko "settings.local.json suivi (mauvais)"
mkdir -p design/maquettes && echo "<html>" > design/maquettes/ecran.html
git check-ignore -q design/maquettes/ecran.html && ko "maquettes ignorées (mauvais)" || ok "maquettes suivies par git"
git check-ignore -q .claude/settings.json && ko ".claude/settings.json ignoré (mauvais)" || ok ".claude/settings.json non ignoré"
echo "cahier des charges" > brief/specs.md
git check-ignore -q brief/specs.md && ok "brief/ ignoré par git" || ko "brief/ suivi (mauvais)"
git ls-files | grep -q 'brief/' && ko "brief/ présent dans le commit" || ok "brief/ absent du commit"
[ -f brief/README.md ] && ok "brief/README.md sur le disque malgré l'ignore" || ko "brief/README.md absent"

# git add ciblé : les fichiers étrangers ne doivent pas entrer dans le commit
# Le .env porte une valeur volontairement factice : l'assertion ne regarde que
# les noms de fichiers, jamais leur contenu. Pas de chaîne évoquant un secret
# ici - elle ferait réagir un scanner et arrêterait un relecteur pour rien.
fresh git-etrangers
echo "CLE=valeur-bidon" > .env; echo "brouillon" > notes.txt
mkdir -p src && echo "x" > src/vieux.js
bash "$SCRIPT" >/dev/null 2>&1
git ls-files | grep -qE '\.env|notes\.txt|vieux\.js' && ko "fichier étranger commité" || ok "aucun fichier étranger commité"
check "commit ciblé : 15 fichiers" "$(git ls-files | wc -l | tr -d ' ')" "15"

fresh git-gitignore-pre && printf 'node_modules/\n' > .gitignore
bash "$SCRIPT" >/dev/null 2>&1
git ls-files | grep -qx '.gitignore' && ok ".gitignore préexistant modifié : commité" || ko ".gitignore absent du commit"

fresh git-rien-de-neuf && bash "$SCRIPT" >/dev/null 2>&1 && rm -rf .git
out=$(bash "$SCRIPT" 2>&1); rc=$?
check "tout préexiste, dépôt absent : pas d'échec" "$rc" "0"
echo "$out" | grep -q "rien de neuf" && ok "message explicite si rien à commiter" || ko "message manquant"

echo ""
echo "════════════════════════════════════════════════════════"
echo " 10. PROTECTION DU CHANGELOG"
echo "════════════════════════════════════════════════════════"

# --- GitHub, le défaut -------------------------------------------------------
fresh chg-github && bash "$SCRIPT" >/dev/null 2>&1
[ -f .ci/check-changelog.sh ] && ok "défaut : .ci/check-changelog.sh créé" || ko ".ci/check-changelog.sh manquant"
[ -f .github/pull_request_template.md ] && ok "défaut : template PR créé" || ko "template PR manquant"
[ -f .github/workflows/changelog.yml ] && ok "défaut : workflow créé" || ko "workflow manquant"
[ ! -d .gitlab ] && ok "défaut : aucun .gitlab/" || ko "défaut : .gitlab/ créé à tort"
[ ! -f .gitlab-ci.yml ] && ok "défaut : aucun .gitlab-ci.yml" || ko "défaut : .gitlab-ci.yml créé à tort"
grep -q "fetch-depth: 0" .github/workflows/changelog.yml && ok "workflow : fetch-depth 0" || ko "fetch-depth manquant, base de fusion absente du clone"
grep -q "skip-changelog" .github/workflows/changelog.yml && ok "workflow : échappatoire skip-changelog" || ko "échappatoire absente"
grep -qxF 'CHANGELOG.md merge=union' .gitattributes && ok "défaut : merge=union déclaré" || ko "merge=union absent"

# --- GitLab ------------------------------------------------------------------
fresh chg-gitlab && bash "$SCRIPT" --gitlab >/dev/null 2>&1
[ -f .ci/check-changelog.sh ] && ok "--gitlab : .ci/check-changelog.sh créé" || ko ".ci/check-changelog.sh manquant"
[ -f .gitlab/merge_request_templates/Default.md ] && ok "--gitlab : template MR créé" || ko "template MR manquant"
[ -f .gitlab-ci.yml ] && ok "--gitlab : .gitlab-ci.yml créé" || ko ".gitlab-ci.yml manquant"
[ ! -d .github ] && ok "--gitlab : aucun .github/" || ko "--gitlab : .github/ créé à tort"
grep -q "GIT_DEPTH: 0" .gitlab-ci.yml && ok "gitlab-ci : GIT_DEPTH 0" || ko "GIT_DEPTH manquant, clone superficiel"
grep -q "merge_request_event" .gitlab-ci.yml && ok "gitlab-ci : limité aux MR" || ko "règle merge_request_event absente"

# --- --no-docs : rien à protéger ---------------------------------------------
fresh chg-nodocs && out=$(bash "$SCRIPT" --no-docs --gitlab 2>&1)
[ ! -d .ci ] && ok "--no-docs : aucun .ci/" || ko "--no-docs : .ci/ créé quand même"
[ ! -d .github ] && ok "--no-docs : aucun .github/" || ko "--no-docs : .github/ créé quand même"
[ ! -d .gitlab ] && ok "--no-docs : aucun .gitlab/" || ko "--no-docs : .gitlab/ créé quand même"
grep -qxF 'CHANGELOG.md merge=union' .gitattributes && ko "--no-docs : merge=union sur un fichier absent" || ok "--no-docs : aucun merge=union"
echo "$out" | grep -q -- "--gitlab ignoré" && ok "--gitlab sans docs : signalé" || ko "combinaison ignorée en silence"

# --- check-changelog.sh, en conditions réelles -------------------------------
# Le script est le seul élément commun aux deux forges : s'il est faux, les
# deux CI le sont. Testé dans les deux sens plutôt que sur sa seule présence.
fresh chg-fonctionnel && bash "$SCRIPT" >/dev/null 2>&1
BR=$(git branch --show-current)
git checkout -q -b feat/test
echo "x" > app.js && git add app.js && git commit -qm "feat: sans changelog"
bash .ci/check-changelog.sh "$BR" >/dev/null 2>&1
check "check-changelog : échoue sans entrée" "$?" "1"
printf '\n- Nouvelle entrée\n' >> CHANGELOG.md
git add CHANGELOG.md && git commit -qm "docs: avec changelog"
bash .ci/check-changelog.sh "$BR" >/dev/null 2>&1
check "check-changelog : passe avec entrée" "$?" "0"

# --- merge=union, en conditions réelles --------------------------------------
# Deux branches issues du même point qui écrivent sous [Non publié] : sans le
# pilote union, git s'arrête sur un conflit qui n'en est pas un.
fresh chg-union && bash "$SCRIPT" >/dev/null 2>&1
BR=$(git branch --show-current)
git checkout -q -b feat/a
reecrire CHANGELOG.md '/^- Structure initiale/ { print "- Entrée A" } { print }'
git commit -qam "docs: A"
git checkout -q "$BR" && git checkout -q -b feat/b
reecrire CHANGELOG.md '/^- Structure initiale/ { print "- Entrée B" } { print }'
git commit -qam "docs: B"
git checkout -q "$BR"
git merge -q --no-edit feat/a >/dev/null 2>&1
git merge --no-edit feat/b >/dev/null 2>&1
check "merge=union : fusion sans conflit" "$?" "0"
[ -z "$(git diff --name-only --diff-filter=U)" ] && ok "merge=union : aucun conflit en suspens" || ko "conflit laissé sur CHANGELOG.md"
grep -q "Entrée A" CHANGELOG.md && grep -q "Entrée B" CHANGELOG.md && ok "merge=union : les deux entrées conservées" || ko "une entrée perdue à la fusion"

# --- fichiers CI commités ----------------------------------------------------
fresh chg-commit && bash "$SCRIPT" >/dev/null 2>&1
git ls-files | grep -qx '.ci/check-changelog.sh' && ok "check-changelog.sh commité" || ko "check-changelog.sh non commité"
git ls-files | grep -qx '.github/workflows/changelog.yml' && ok "workflow commité" || ko "workflow non commité"
git ls-files | grep -qx '.gitattributes' && ok ".gitattributes commité" || ko ".gitattributes non commité"

echo ""
echo "════════════════════════════════════════════════════════"
echo " 11. OWASP : IDEMPOTENCE PAR SECTION"
echo "════════════════════════════════════════════════════════"

owasp_web()    { grep -c '^| A[0-9]' docs/security/owasp.md; }
owasp_mobile() { grep -c '^| M[0-9]' docs/security/owasp.md; }

# --- accumulation dans les deux sens ----------------------------------------
fresh ow-accum && bash "$SCRIPT" >/dev/null 2>&1
check "défaut : 10 lignes web"        "$(owasp_web)"    "10"
check "défaut : aucune ligne mobile"  "$(owasp_mobile)" "0"
bash "$SCRIPT" --mobile >/dev/null 2>&1
check "+ --mobile : web conservé"     "$(owasp_web)"    "10"
check "+ --mobile : mobile ajouté"    "$(owasp_mobile)" "10"

fresh ow-inverse && bash "$SCRIPT" --mobile >/dev/null 2>&1
check "--mobile seul : aucune ligne web" "$(owasp_web)" "0"
bash "$SCRIPT" >/dev/null 2>&1
check "ordre inverse : mobile conservé" "$(owasp_mobile)" "10"
check "ordre inverse : web ajouté"      "$(owasp_web)"    "10"

# --- aucun doublon, quel que soit le nombre de relances ----------------------
fresh ow-relances && bash "$SCRIPT" >/dev/null 2>&1
bash "$SCRIPT" >/dev/null 2>&1
bash "$SCRIPT" --mobile >/dev/null 2>&1
bash "$SCRIPT" --mobile >/dev/null 2>&1
check "4 relances : toujours 10 lignes web"    "$(owasp_web)"    "10"
check "4 relances : toujours 10 lignes mobile" "$(owasp_mobile)" "10"
check "4 relances : un seul titre ## Web"      "$(grep -c '^## Web - ' docs/security/owasp.md)"    "1"
check "4 relances : un seul titre ## Mobile"   "$(grep -c '^## Mobile - ' docs/security/owasp.md)" "1"
check "4 relances : un seul bloc ## Notes"     "$(grep -c '^## Notes$' docs/security/owasp.md)"    "1"

# --- structure du fichier ----------------------------------------------------
fresh ow-structure && bash "$SCRIPT" >/dev/null 2>&1 && bash "$SCRIPT" --mobile >/dev/null 2>&1
head -1 docs/security/owasp.md | grep -qx '# Sécurité - OWASP' && ok "titre principal neutre" || ko "titre principal encore lié à un référentiel"
# Les checklists doivent précéder le séparateur, les notes le suivre.
sep=$(grep -n '^---$' docs/security/owasp.md | head -1 | cut -d: -f1)
mob=$(grep -n '^## Mobile - ' docs/security/owasp.md | cut -d: -f1)
notes=$(grep -n '^## Notes$' docs/security/owasp.md | cut -d: -f1)
[ "$mob" -lt "$sep" ] && ok "sections insérées avant le séparateur" || ko "section après le séparateur"
[ "$notes" -gt "$sep" ] && ok "## Notes reste en fin de fichier" || ko "## Notes déplacé"

# --- migration d'un fichier ancien format, déjà rempli -----------------------
# Le cas qui compte : un owasp.md généré par une version antérieure, dont les
# colonnes ont été remplies à la main. Rien de ce contenu ne doit bouger.
ancien_fichier() {
  mkdir -p docs/security
  cat > docs/security/owasp.md << 'OWEOF'
# Sécurité - OWASP Top 10:2025

Créé le 2026-01-15 · Dernière revue : 2026-06-01

| # | Point | État | Où c'est traité |
|---|---|---|---|
| A01 | Broken Access Control (inclut SSRF) | fait | apps/backend/src/auth/guard.ts |
| A05 | Injection | fait | packages/shared/db/query.ts |

---

## Notes

Exception assumée sur A07 : SSO prévu en phase 2.
OWEOF
}

fresh ow-migration && ancien_fichier && bash "$SCRIPT" --mobile >/dev/null 2>&1
grep -qF '| A01 | Broken Access Control (inclut SSRF) | fait | apps/backend/src/auth/guard.ts |' docs/security/owasp.md \
  && ok "migration : ligne remplie intacte" || ko "migration : ligne remplie altérée"
grep -qF 'Exception assumée sur A07 : SSO prévu en phase 2.' docs/security/owasp.md \
  && ok "migration : notes intactes" || ko "migration : notes perdues"
head -1 docs/security/owasp.md | grep -qx '# Sécurité - OWASP' && ok "migration : titre normalisé" || ko "migration : titre non normalisé"
check "migration : titre ## Web inséré" "$(grep -c '^## Web - ' docs/security/owasp.md)" "1"
check "migration : mobile ajouté"       "$(owasp_mobile)" "10"
check "migration : web toujours à 2 lignes" "$(owasp_web)" "2"

# --- titre retouché par l'utilisateur : jamais réécrit ----------------------
fresh ow-titre-perso && ancien_fichier
reecrire docs/security/owasp.md 'NR==1 { print "# Sécurité — OWASP Top 10:2025 (backend uniquement)"; next } { print }'
bash "$SCRIPT" --mobile >/dev/null 2>&1
head -1 docs/security/owasp.md | grep -qxF '# Sécurité — OWASP Top 10:2025 (backend uniquement)' \
  && ok "titre retouché : conservé tel quel" || ko "titre retouché écrasé par le script"
check "titre retouché : mobile ajouté quand même" "$(owasp_mobile)" "10"

# --- rollback : un fichier préexistant modifié doit être restauré ------------
fresh ow-rollback && ancien_fichier
avant=$(cat docs/security/owasp.md)
fail_run --mobile
check "rollback : owasp.md préexistant restauré à l'identique" "$(cat docs/security/owasp.md)" "$avant"

echo ""
echo "════════════════════════════════════════════════════════"
echo " 12. CHANGELOG DU DÉPÔT"
echo "════════════════════════════════════════════════════════"

CHG="$(dirname "$SCRIPT_ABS")/changelog.sh"
[ -f "$CHG" ] && ok "changelog.sh présent" || ko "changelog.sh manquant"
bash -n "$CHG" 2>/dev/null && ok "changelog.sh : syntaxe valide" || ko "changelog.sh : syntaxe"

# Dépôt jouet : les commits doivent toucher de vrais fichiers. Le générateur
# écarte par pathspec les commits qui ne modifient que CHANGELOG.md, ce qui
# écarte aussi les commits vides.
fresh chg-generation
git init -q .
ecrire_et_commiter() { echo "$2" > "$2.txt"; git add "$2.txt" 2>/dev/null; git commit -qm "$1" 2>/dev/null; }
ecrire_et_commiter "feat: une nouveauté visible"  a
ecrire_et_commiter "fix: une correction utile"    b
ecrire_et_commiter "chore(outils): tâche interne" c
bash "$CHG" >/dev/null 2>&1

grep -qx '### Ajouté' CHANGELOG.md && ok "génération : rubrique Ajouté" || ko "rubrique Ajouté absente"
grep -qx '### Corrigé' CHANGELOG.md && ok "génération : rubrique Corrigé" || ko "rubrique Corrigé absente"
grep -qxF -- '- une nouveauté visible' CHANGELOG.md && ok "génération : préfixe feat retiré" || ko "préfixe non retiré"
grep -qxF -- '- tâche interne' CHANGELOG.md && ok "génération : portée entre parenthèses reconnue" || ko "chore(outils) non reconnu"
grep -q 'Non publié' CHANGELOG.md && ok "génération : section Non publié sans tag" || ko "section Non publié absente"

# Idempotence : régénérer ne doit rien changer, sinon la vérification CI
# échouerait à chaque passage.
avant_chg=$(cat CHANGELOG.md); bash "$CHG" >/dev/null 2>&1
check "génération idempotente" "$(cat CHANGELOG.md)" "$avant_chg"

bash "$CHG" --verifier >/dev/null 2>&1 && ok "vérification : à jour reconnu" || ko "à jour non reconnu"
echo "- entrée ajoutée à la main" >> CHANGELOG.md
bash "$CHG" --verifier >/dev/null 2>&1 && ko "dérive non détectée" || ok "vérification : dérive détectée"

# Un commit qui ne touche que CHANGELOG.md ne doit pas s'ajouter lui-même,
# sans quoi le fichier serait périmé au moment même où on le commite.
bash "$CHG" >/dev/null 2>&1
git add CHANGELOG.md 2>/dev/null && git commit -qm "docs: régénérer le CHANGELOG" 2>/dev/null
bash "$CHG" --verifier >/dev/null 2>&1 && ok "commit changelog-only exclu de lui-même" || ko "le commit du changelog se référence"

echo ""
echo "════════════════════════════════════════════════════════"
printf " RÉSULTAT : %d réussis, %d échoués\n" "$PASS" "$FAIL"
echo "════════════════════════════════════════════════════════"
cd /; rm -rf "$BASE"
[ "$FAIL" -eq 0 ]
