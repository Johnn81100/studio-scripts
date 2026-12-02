#!/usr/bin/env bash
# ============================================================================
# test-init-project.sh - suite de tests pour init-project.sh
#
# Usage : ./test-init-project.sh /chemin/vers/init-project.sh
#
# Chaque test part d'un dossier neuf sous /tmp. Aucun effet sur tes projets.
# ============================================================================
# shellcheck disable=SC2016
#
# SC2016 - « les expressions ne s'étendent pas dans des quotes simples ».
#   C'est le but : ce sont des motifs grep qui doivent rester littéraux.
#
# SC2015 n'est plus désactivé : les assertions sont écrites en if/then/else
# et non en `A && ok || ko`. Ce n'est pas qu'une affaire de linter - la forme
# && || perdait ses tests dès qu'une condition contenait un pipe, cas où le
# `ok` partait dans le pipe au lieu de s'afficher. La forme if garde aussi
# deux messages distincts, succès et échec.
#   C'est le but : ce sont des motifs grep qui doivent rester littéraux.

SCRIPT="${1:-}"
[ -f "$SCRIPT" ] || { echo "Usage: $0 /chemin/vers/init-project.sh"; exit 1; }
SCRIPT=$(cd "$(dirname "$SCRIPT")" && pwd)/$(basename "$SCRIPT")

BASE=$(mktemp -d)
PASS=0; FAIL=0; SKIP=0

ok()   { PASS=$((PASS+1)); echo "  ✓ $1"; }
ko()   { FAIL=$((FAIL+1)); echo "  ✗ $1"; }
check(){ if [ "$2" = "$3" ]; then ok "$1"; else ko "$1 (attendu: $3 / obtenu: $2)"; fi; }

# Un cas sauté n'est ni réussi ni échoué, mais il compte : c'est en
# n'en gardant aucune trace qu'une suite verte sous Git Bash a laissé
# passer trois commits rouges sur Ubuntu et macOS.
saute(){ SKIP=$((SKIP+1)); echo "  – $1, test sauté"; }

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
if bash -n "$SCRIPT" 2>/dev/null; then ok "syntaxe bash valide"; else ko "syntaxe bash"; fi
if command -v shellcheck >/dev/null 2>&1; then
  if shellcheck "$SCRIPT" >/dev/null 2>&1; then ok "shellcheck sans avertissement"; else ko "shellcheck"; fi
else
  saute "shellcheck non installé"
fi
if grep -q 'set -Eeuo pipefail' "$SCRIPT"; then ok "set -Eeuo pipefail présent"; else ko "flags set manquants"; fi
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
for f in "$SCRIPT" "$DEPOT/test-init-project.sh" "$DEPOT/changelog.sh" "$DEPOT/verifier-version.sh"; do
  [ -f "$f" ] || continue
  if grep -nE '^[^#]*\bsed\b' "$f" | grep -qv 'exempt-portabilite'; then   # exempt-portabilite
    fautifs="$fautifs $(basename "$f")"
  fi
done
if [ -z "$fautifs" ]; then ok "aucun appel à sed dans les quatre scripts"; else ko "appel à sed :$fautifs (portabilité BSD/GNU rompue)"; fi   # exempt-portabilite
if grep -qE '^trap .*rollback.*ERR' "$SCRIPT"; then ok "trap ERR déclaré"; else ko "trap ERR absent"; fi
if grep -qF 'rollback $LINENO "$BASH_COMMAND"' "$SCRIPT"; then ok "trap ERR transmet ligne et commande"; else ko "trap ERR sans diagnostic de cause"; fi

echo ""
echo "════════════════════════════════════════════════════════"
echo " 1bis. MODÈLES ET RÉSOLUTION DE CHEMIN"
echo "════════════════════════════════════════════════════════"

SCRIPT_ABS=$(cd -P "$(dirname "$SCRIPT")" && pwd)/$(basename "$SCRIPT")
if [ -d "$(dirname "$SCRIPT_ABS")/templates" ]; then ok "templates/ présent à côté du script"; else ko "templates/ manquant"; fi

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
if echo "$out" | grep -q "Modèles introuvables"; then ok "modèles absents : message explicite"; else ko "message absent"; fi
if [ ! -d design ]; then ok "modèles absents : rien créé"; else ko "des fichiers ont été créés"; fi

# Appel via un lien symbolique : BASH_SOURCE donne le chemin du lien, pas la
# cible. Sans la boucle de résolution, templates/ serait cherché à côté du
# lien. Sauté là où le système ne crée pas de vrai lien (Windows sans droits).
fresh tpl-symlink
mkdir -p bin
if ln -s "$SCRIPT_ABS" bin/lien 2>/dev/null && [ -L bin/lien ]; then
  bash bin/lien --web --github >/dev/null 2>&1
  if [ -f design/contexte.md ]; then ok "appel par symlink : modèles résolus"; else ko "symlink : modèles introuvables"; fi
else
  saute "liens symboliques indisponibles"
fi

echo ""
echo "════════════════════════════════════════════════════════"
echo " 2. OPTIONS"
echo "════════════════════════════════════════════════════════"

fresh opt-defaut && bash "$SCRIPT" --web --github >/dev/null 2>&1
if [ -f docs/architecture.md ]; then ok "--web --github : docs/ créé"; else ko "--web --github : docs/ manquant"; fi
if grep -q "Top 10:2025" docs/security/owasp.md; then ok "--web --github : variante web"; else ko "--web --github : mauvaise variante"; fi

fresh opt-mobile && bash "$SCRIPT" --mobile --github --github >/dev/null 2>&1
if grep -q "Mobile Top 10" docs/security/owasp.md; then ok "--mobile : variante mobile"; else ko "--mobile : mauvaise variante"; fi

fresh opt-nodocs && bash "$SCRIPT" --no-docs >/dev/null 2>&1
if [ ! -d docs ]; then ok "--no-docs : aucun docs/"; else ko "--no-docs : docs/ créé quand même"; fi
if [ -d design/maquettes ]; then ok "--no-docs : design/ créé quand même"; else ko "--no-docs : design/ manquant"; fi
if [ ! -d design/exports ]; then ok "design/exports/ supprimé du script"; else ko "design/exports/ encore créé"; fi
if [ ! -f CHANGELOG.md ]; then ok "--no-docs : aucun CHANGELOG.md"; else ko "--no-docs : CHANGELOG.md créé quand même"; fi

fresh opt-combo && bash "$SCRIPT" --mobile --github --github --no-docs >/dev/null 2>&1
fresh opt-combo-msg; out=$(bash "$SCRIPT" --mobile --github --github --no-docs 2>&1)
if echo "$out" | grep -q -- "--web/--mobile sans effet"; then ok "--mobile --no-docs : ignoré signalé"; else ko "combinaison sans objet non signalée"; fi
fresh opt-nodocs-msg; out=$(bash "$SCRIPT" --no-docs 2>&1)
if echo "$out" | grep -q -- "--web/--mobile sans effet"; then ko "avertissement à tort sur --no-docs seul"; else ok "--no-docs seul : aucun avertissement"; fi
if [ ! -d docs ]; then ok "--mobile --no-docs : combinaison acceptée"; else ko "combinaison refusée"; fi

fresh opt-inverse && bash "$SCRIPT" --no-docs --mobile >/dev/null 2>&1
if [ ! -d docs ]; then ok "ordre des options indifférent"; else ko "ordre des options significatif"; fi

# --no-design : un projet sans interface n'a ni design/ ni la case qui le
# rappelle dans le template de PR.
fresh opt-nodesign && bash "$SCRIPT" --web --github --gitlab --no-design >/dev/null 2>&1
if [ ! -d design ]; then ok "--no-design : aucun design/"; else ko "--no-design : design/ créé quand même"; fi
if [ -f docs/architecture.md ] && [ -f brief/README.md ]; then ok "--no-design : docs/ et brief/ créés"; else ko "--no-design : docs/ ou brief/ manquant"; fi
for f in .github/pull_request_template.md .gitlab/merge_request_templates/Default.md; do
  if grep -q "design/contexte.md" "$f"; then ko "--no-design : case design dans $f"; else ok "--no-design : $f sans case design"; fi
done
if grep -q "design/contexte.md" "$DEPOT/templates/.github/pull_request_template.md"; then ok "--no-design : le modèle garde sa case"; else ko "modèle de PR sans case design"; fi
# Relancé sans le flag, un projet échafaudé qui n'a plus de design/ : le
# script recrée le dossier, mais il le dit avant.
out=$(bash "$SCRIPT" --web --github --gitlab --simuler 2>&1)
if echo "$out" | grep -q -- "relance avec --no-design"; then ok "design/ retiré : la relance le signale"; else ko "design/ retiré : recréé sans un mot"; fi
out=$(bash "$SCRIPT" --web --github --gitlab --no-design --simuler 2>&1)
if echo "$out" | grep -q -- "relance avec --no-design"; then ko "avertissement à tort avec --no-design"; else ok "--no-design : aucun avertissement"; fi
# Le refus se souvient : la commande suggérée ne doit pas recréer design/.
out=$(bash "$SCRIPT" 2>&1)
if echo "$out" | grep -qF -- "init-project --web --github --gitlab --no-design"; then ok "refus : --no-design dans la commande suggérée"; else ko "refus : la suggestion recréerait design/"; fi
# Un projet neuf n'a pas encore de design/ : rien à signaler.
fresh opt-design-neuf; out=$(bash "$SCRIPT" --web --github 2>&1)
if echo "$out" | grep -q -- "relance avec --no-design"; then ko "avertissement design/ sur un projet neuf"; else ok "projet neuf : aucun avertissement design/"; fi
fresh opt-nodesign-nodocs && bash "$SCRIPT" --no-docs --no-design >/dev/null 2>&1
if [ ! -d design ] && [ ! -d docs ] && [ -f AGENTS.md ]; then ok "--no-docs --no-design : combinaison acceptée"; else ko "--no-docs --no-design : résultat inattendu"; fi

fresh opt-inconnue
out=$(bash "$SCRIPT" --nawak 2>&1); rc=$?
check "option inconnue : code retour 1" "$rc" "1"
if echo "$out" | grep -q "Option inconnue"; then ok "option inconnue : message clair"; else ko "message absent"; fi
if [ ! -d design ]; then ok "option inconnue : rien créé"; else ko "option inconnue : fichiers créés"; fi

# Aucun défaut : la forge et le référentiel OWASP décident de fichiers
# commités, et un défaut les choisissait en silence. Le refus est la seule
# documentation que l'on lise à dix lancements par an - il doit donc nommer
# les deux manques d'un coup, et ne rien créer.
fresh opt-nu
out=$(bash "$SCRIPT" 2>&1); rc=$?
check "sans flag : code retour 1" "$rc" "1"
if echo "$out" | grep -q -- "--web"; then ok "sans flag : le message nomme --web"; else ko "message sans --web"; fi
if echo "$out" | grep -q -- "--gitlab"; then ok "sans flag : le message nomme --gitlab"; else ko "message sans --gitlab"; fi
if echo "$out" | grep -q -- "--web --github"; then ok "sans flag : un exemple complet est donné"; else ko "aucun exemple dans le message"; fi
if [ ! -d design ] && [ ! -d docs ]; then ok "sans flag : rien créé"; else ko "sans flag : fichiers créés"; fi

fresh opt-forge-seule
out=$(bash "$SCRIPT" --github 2>&1); rc=$?
check "forge seule : refusée" "$rc" "1"
if echo "$out" | grep -q "Référentiel OWASP"; then ok "forge seule : seul l'OWASP est réclamé"; else ko "OWASP non réclamé"; fi
if echo "$out" | grep -q "^   Forge"; then ko "forge réclamée alors qu'elle est fournie"; else ok "forge fournie : non réclamée"; fi

fresh opt-owasp-seul
out=$(bash "$SCRIPT" --web 2>&1); rc=$?
check "référentiel seul : refusé" "$rc" "1"
if echo "$out" | grep -q "^   Forge"; then ok "référentiel seul : seule la forge est réclamée"; else ko "forge non réclamée"; fi

# Un projet déjà échafaudé porte la réponse sur son disque. Le refus la lit et
# reconstruit la commande d'origine - sans rien décider : elle se retape à la
# main, et c'est ce geste qui fait qu'on la regarde au lieu de la subir.
fresh sug-neuf
out=$(bash "$SCRIPT" 2>&1)
if echo "$out" | grep -q "Ce projet porte déjà"; then ko "projet neuf : suggestion sortie de nulle part"; else ok "projet neuf : aucune suggestion"; fi
if echo "$out" | grep -q "Référentiel OWASP"; then ok "projet neuf : le catalogue est affiché"; else ko "catalogue absent"; fi

fresh sug-existant && bash "$SCRIPT" --web --gitlab >/dev/null 2>&1
out=$(bash "$SCRIPT" 2>&1)
if echo "$out" | grep -q -- "init-project --web --gitlab"; then ok "projet existant : commande d'origine reconstruite"; else ko "commande non suggérée"; fi
if echo "$out" | grep -q "Référentiel OWASP   --web"; then ko "catalogue empilé sur la suggestion"; else ok "projet reconnu : le catalogue laisse la place au rappel"; fi
if echo "$out" | grep -q -- "--simuler"; then ok "suggestion : renvoie vers --simuler"; else ko "--simuler non mentionné"; fi

fresh sug-mobile && bash "$SCRIPT" --mobile --github >/dev/null 2>&1
out=$(bash "$SCRIPT" 2>&1)
if echo "$out" | grep -q -- "init-project --mobile --github"; then ok "suggestion : mobile + github reconnus"; else ko "mauvaise suggestion"; fi

fresh sug-deux && bash "$SCRIPT" --web --mobile --gitlab >/dev/null 2>&1
out=$(bash "$SCRIPT" 2>&1)
if echo "$out" | grep -q -- "init-project --web --mobile --gitlab"; then ok "suggestion : les deux référentiels rendus"; else ko "référentiel manquant dans la suggestion"; fi

# Un seul axe lisible : on montre ce qu'on a trouvé, mais pas de commande -
# incomplète, elle serait refusée à son tour.
fresh sug-moitie && mkdir -p .github/workflows && : > .github/workflows/changelog.yml
out=$(bash "$SCRIPT" 2>&1)
if echo "$out" | grep -q "Ce projet porte déjà"; then ok "moitié lisible : la forge trouvée est montrée"; else ko "détection partielle muette"; fi
if echo "$out" | grep -q "Référentiel OWASP"; then ok "moitié lisible : catalogue pour l'axe inconnu"; else ko "catalogue absent sur l'axe inconnu"; fi
if echo "$out" | grep -q "La commande qui l'a créé"; then ko "commande incomplète suggérée"; else ok "moitié lisible : aucune commande suggérée"; fi
if echo "$out" | grep -q "^   Forge  "; then ko "forge réclamée alors qu'elle est lisible"; else ok "moitié lisible : la forge n'est pas re-cataloguée"; fi

# Le repère est le fichier généré, jamais le dossier.
fresh sug-faux-positif && mkdir -p .github && echo "* @moi" > .github/CODEOWNERS
out=$(bash "$SCRIPT" 2>&1)
if echo "$out" | grep -q "Ce projet porte déjà"; then ko "faux positif : .github/CODEOWNERS pris pour un signal"; else ok ".github/CODEOWNERS : pas un signal"; fi

# --no-docs se suffit : sans docs/ il n'y a ni checklist ni CHANGELOG, donc
# aucun des deux choix ne s'applique. L'exiger quand même serait de la
# cérémonie pure.
fresh opt-nodocs-nu && bash "$SCRIPT" --no-docs >/dev/null 2>&1
if [ -d design ]; then ok "--no-docs seul : accepté sans autre flag"; else ko "--no-docs seul refusé"; fi

# Les deux référentiels en un seul lancement : un monorepo a deux surfaces
# d'attaque, et elles tiennent dans un seul owasp.md.
fresh opt-web-mobile && bash "$SCRIPT" --web --mobile --github >/dev/null 2>&1
check "--web --mobile : 10 lignes web" "$(grep -c '^| A[0-9]' docs/security/owasp.md)" "10"
check "--web --mobile : 10 lignes mobile" "$(grep -c '^| M[0-9]' docs/security/owasp.md)" "10"
if grep -q '^## Web - ' docs/security/owasp.md && grep -q '^## Mobile - ' docs/security/owasp.md; then ok "--web --mobile : deux sections titrées"; else ko "sections manquantes"; fi

# Les deux forges aussi : un dépôt miroir n'a rien d'absurde, et rien ne
# justifierait de refuser une combinaison qui marche en deux lancements.
fresh opt-deux-forges && bash "$SCRIPT" --web --github --gitlab >/dev/null 2>&1
if [ -f .github/workflows/changelog.yml ] && [ -f .gitlab-ci.yml ]; then ok "--github --gitlab : les deux générées"; else ko "une seule forge générée"; fi
echo ""
echo "════════════════════════════════════════════════════════"
echo " 2bis. SIMULATION"
echo "════════════════════════════════════════════════════════"

# L'invariant de --simuler, et le seul qui compte : le dossier ne bouge pas.
# Une lecture du code ne le garantit pas - il y a onze points d'écriture et
# il suffit d'en oublier un. Ce test les couvre tous d'un coup, y compris
# ceux qu'une version future ajouterait.
fresh sim-vide
out=$(bash "$SCRIPT" --web --github --simuler 2>&1); rc=$?
check "simulation : code retour 0" "$rc" "0"
check "simulation sur dossier vide : rien créé" "$(find . -mindepth 1 | wc -l | tr -d ' ')" "0"
if echo "$out" | grep -q "serait créé"; then ok "simulation : annonce ce qui serait créé"; else ko "aucune annonce"; fi
if echo "$out" | grep -q "Simulation terminée"; then ok "simulation : bilan final explicite"; else ko "bilan absent"; fi
if [ ! -d .git ]; then ok "simulation : aucun git init"; else ko "git init exécuté en simulation"; fi
if echo "$out" | grep -q "No such file"; then ko "simulation : erreurs grep sur fichiers absents"; else ok "simulation : aucune erreur parasite"; fi

# Sur un projet vivant, à moitié construit et retouché à la main : c'est là
# qu'on lance --simuler pour de vrai, et c'est là qu'une écriture oubliée
# ferait le plus de dégâts.
fresh sim-existant && bash "$SCRIPT" --web --gitlab >/dev/null 2>&1
rm -rf docs/adr AGENTS.md
echo "mes notes" > docs/architecture.md
avant=$(find . -path ./.git -prune -o -type f -print | sort | xargs cksum | cksum)
out=$(bash "$SCRIPT" --web --mobile --gitlab --simuler 2>&1)
apres=$(find . -path ./.git -prune -o -type f -print | sort | xargs cksum | cksum)
check "simulation sur projet existant : dossier inchangé" "$apres" "$avant"
if grep -q "mes notes" docs/architecture.md; then ok "simulation : fichier retouché intact"; else ko "fichier de l'utilisateur modifié"; fi
if echo "$out" | grep -q "checklist mobile serait ajoutée"; then ok "simulation : section OWASP manquante annoncée"; else ko "ajout OWASP non annoncé"; fi
if echo "$out" | grep -q "0000-template.md - serait créé"; then ok "simulation : fichier supprimé annoncé comme recréé"; else ko "recréation non annoncée"; fi
if echo "$out" | grep -q "architecture.md - déjà présent"; then ok "simulation : fichier présent annoncé comme conservé"; else ko "conservation non annoncée"; fi

# La simulation doit décrire le lancement réel, pas un autre : mêmes fichiers,
# au temps du verbe près.
fresh sim-fidele-a; bash "$SCRIPT" --mobile --github --simuler 2>&1 | grep -o '^   [^ ]*\.md' | sort > "$BASE/sim.txt"
fresh sim-fidele-b; bash "$SCRIPT" --mobile --github 2>&1 | grep -o '^   [^ ]*\.md' | sort > "$BASE/reel.txt"
if diff -q "$BASE/sim.txt" "$BASE/reel.txt" >/dev/null; then ok "simulation : même liste de fichiers que le lancement réel"; else ko "la simulation diverge du réel"; fi

# Le contrat d'options vaut aussi en simulation : elle simule une commande
# précise, pas une commande à trous.
fresh sim-sans-flag
out=$(bash "$SCRIPT" --simuler 2>&1); rc=$?
check "simulation sans flag : refusée comme le reste" "$rc" "1"


echo ""
echo "════════════════════════════════════════════════════════"
echo " 3. GARDE-FOUS"
echo "════════════════════════════════════════════════════════"

out=$(cd "$HOME" && bash "$SCRIPT" --web --github 2>&1); rc=$?
check "refus depuis \$HOME" "$rc" "1"
out=$(cd / && bash "$SCRIPT" --web --github 2>&1); rc=$?
check "refus depuis /" "$rc" "1"

echo ""
echo "════════════════════════════════════════════════════════"
echo " 4. IDEMPOTENCE"
echo "════════════════════════════════════════════════════════"

fresh idem && bash "$SCRIPT" --web --github >/dev/null 2>&1
echo "MODIFIÉ PAR L'UTILISATEUR" >> docs/architecture.md
echo "note perso" >> design/contexte.md
echo "## [1.0.0] - $(date +%Y-%m-%d)" >> CHANGELOG.md
bash "$SCRIPT" --web --github >/dev/null 2>&1
if grep -q "MODIFIÉ PAR L'UTILISATEUR" docs/architecture.md; then ok "2e run : architecture.md non écrasé"; else ko "architecture.md écrasé"; fi
if grep -q "note perso" design/contexte.md; then ok "2e run : contexte.md non écrasé"; else ko "contexte.md écrasé"; fi
if grep -q '\[1.0.0\]' CHANGELOG.md; then ok "2e run : CHANGELOG.md non écrasé"; else ko "CHANGELOG.md écrasé"; fi
check "2e run : pas de doublon .gitignore" "$(wc -l < .gitignore | tr -d ' ')" "2"

fresh idem-variante && bash "$SCRIPT" --web --github >/dev/null 2>&1
bash "$SCRIPT" --mobile --github --github >/dev/null 2>&1
if grep -q "Top 10:2025" docs/security/owasp.md; then ok "relance --mobile : checklist web conservée"; else ko "owasp.md écrasé par la variante"; fi
if grep -q "Mobile Top 10" docs/security/owasp.md; then ok "relance --mobile : checklist mobile ajoutée"; else ko "mobile non ajouté sur fichier existant"; fi

echo ""
echo "════════════════════════════════════════════════════════"
echo " 5. CONTEXTE PRÉEXISTANT"
echo "════════════════════════════════════════════════════════"

fresh pre-design && mkdir -p design && echo "garder" > design/perso.txt
bash "$SCRIPT" --web --github >/dev/null 2>&1
if [ -f design/perso.txt ]; then ok "design/ préexistant : contenu préservé"; else ko "contenu de design/ perdu"; fi

fresh pre-docs && mkdir -p docs && echo "garder" > docs/perso.md
bash "$SCRIPT" --web --github >/dev/null 2>&1
if [ -f docs/perso.md ]; then ok "docs/ préexistant : contenu préservé"; else ko "contenu de docs/ perdu"; fi

fresh pre-gitignore && printf 'node_modules/\n*.log\n' > .gitignore
bash "$SCRIPT" --web --github >/dev/null 2>&1
if grep -qx 'node_modules/' .gitignore; then ok ".gitignore préexistant : lignes conservées"; else ko "lignes perdues"; fi
check ".gitignore : 2 entrées ajoutées" "$(wc -l < .gitignore | tr -d ' ')" "4"

fresh pre-claude-ignore && printf '.claude/\n' > .gitignore
bash "$SCRIPT" --web --github >/dev/null 2>&1
if grep -qx '.claude/settings.local.json' .gitignore; then ok "grep -x : pas de faux positif sur .claude/"; else ko "entrée non ajoutée (bug -x)"; fi
if [ -d .git ]; then ok ".gitignore couvrant un fichier créé : pas de rollback"; else ko "rollback déclenché (git add sur chemin ignoré)"; fi
if git ls-files | grep -q '.claude/settings.json'; then ko "fichier ignoré commité de force"; else ok "fichier ignoré écarté du commit"; fi

fresh pre-claude-dir && mkdir -p .claude/skills && echo "skill" > .claude/skills/test.md
bash "$SCRIPT" --web --github >/dev/null 2>&1
if [ -f .claude/skills/test.md ]; then ok ".claude/ préexistant : skills préservés"; else ko "skills perdus"; fi
if git ls-files | grep -q '.claude/skills/test.md'; then ko "skills préexistants commités (add non ciblé)"; else ok "skills préexistants laissés non suivis"; fi
if git check-ignore -q .claude/skills/test.md; then ko "skills ignorés par git (mauvais)"; else ok "skills non ignorés, prêts à être ajoutés"; fi

# Le cas le plus fréquent sur un projet existant : un CLAUDE.md déjà écrit.
# Il est conservé tel quel - mais AGENTS.md est alors orphelin, Claude Code
# lisant CLAUDE.md et non AGENTS.md. Le script doit le dire sans jamais
# toucher au fichier du dev : deux lignes vertes seraient le pire cas.
fresh pre-claude-md && printf '# Mon projet\n\nRègles perso.\n' > CLAUDE.md
out=$(bash "$SCRIPT" --web --github 2>&1)
if grep -q 'Règles perso' CLAUDE.md; then ok "CLAUDE.md préexistant : contenu préservé"; else ko "CLAUDE.md du dev écrasé"; fi
if grep -qF '@AGENTS.md' CLAUDE.md; then ko "import ajouté d'office dans le CLAUDE.md du dev"; else ok "CLAUDE.md du dev : aucun import ajouté"; fi
case "$out" in *"ne contient pas @AGENTS.md"*) ok "pont manquant signalé";; *) ko "pont manquant non signalé";; esac

# Le même avec l'import déjà en place : aucun avertissement, sinon on
# apprend à ignorer la ligne.
fresh pre-claude-md-pont && printf '@AGENTS.md\n\n# Mon projet\n' > CLAUDE.md
out=$(bash "$SCRIPT" --web --github 2>&1)
case "$out" in *"ne contient pas @AGENTS.md"*) ko "faux positif : import présent, avertissement affiché";; *) ok "import présent : aucun avertissement";; esac


# Le bug qui a motivé la suppression des défauts : un projet GitLab relancé
# sans flag recevait .github/ par défaut, en silence et en vert. Les options
# étant désormais obligatoires, la relance dit ce qu'elle veut - et ne peut
# plus rien décider à la place.
fresh pre-forge-gitlab && bash "$SCRIPT" --web --gitlab >/dev/null 2>&1
bash "$SCRIPT" --web --gitlab >/dev/null 2>&1
if [ ! -d .github ]; then ok "relance --gitlab : aucun .github/ créé"; else ko ".github/ créé dans un projet GitLab"; fi

# L'obligation supprime l'oubli, pas la faute de frappe. Le script fait ce
# qu'on lui dit et signale la contradiction, sans rien décider.
fresh pre-forge-contra && bash "$SCRIPT" --web --gitlab >/dev/null 2>&1
out=$(bash "$SCRIPT" --web --github 2>&1)
if echo "$out" | grep -q "porte déjà une config GitLab"; then ok "contradiction de forge signalée"; else ko "contradiction non signalée"; fi
if [ -d .github ]; then ok "contradiction : le flag explicite fait foi"; else ko "le script a désobéi au flag"; fi

# Le repère, ce sont les fichiers générés par ce script, jamais le dossier :
# un .github/ existe dans quantité de dépôts pour dependabot ou CODEOWNERS.
fresh pre-forge-faux-positif && mkdir -p .github && echo "* @moi" > .github/CODEOWNERS
out=$(bash "$SCRIPT" --web --gitlab 2>&1)
if echo "$out" | grep -q "porte déjà une config GitHub"; then ko "faux positif sur .github/CODEOWNERS"; else ok ".github/ seul : pas pris pour un signal"; fi

fresh pre-git && git init -q . && echo x > fichier.txt && git add . && git commit -qm "existant"
bash "$SCRIPT" --web --github >/dev/null 2>&1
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
if [ ! -d design ]; then ok "rollback : design/ supprimé"; else ko "design/ subsiste"; fi
if [ ! -d docs ]  ; then ok "rollback : docs/ supprimé"  ; else ko "docs/ subsiste"; fi
if [ ! -d .claude ]; then ok "rollback : .claude/ supprimé"; else ko ".claude/ subsiste"; fi
if [ ! -d .git ]  ; then ok "rollback : .git supprimé"   ; else ko ".git subsiste"; fi
if [ ! -f .gitignore ]; then ok "rollback : .gitignore supprimé"; else ko ".gitignore subsiste"; fi

fresh rb-pre-gitignore && printf 'node_modules/\n.claude/\n' > .gitignore
before=$(cat .gitignore); fail_run
check "rollback : .gitignore restauré à l'identique" "$(cat .gitignore)" "$before"

fresh rb-pre-docs && mkdir -p docs && echo "garder" > docs/perso.md
fail_run
if [ -f docs/perso.md ]; then ok "rollback : docs/ préexistant intact"; else ko "docs/ préexistant détruit"; fi
if [ ! -d docs/adr ]; then ok "rollback : docs/adr/ nettoyé"; else ko "docs/adr/ subsiste"; fi

fresh rb-nodocs && fail_run --no-docs
if [ ! -d design ]; then ok "rollback --no-docs : cohérent"; else ko "rollback --no-docs incomplet"; fi

fresh rb-nodesign && fail_run --web --github --no-design
if [ ! -d docs ] && [ ! -d brief ] && [ ! -e .git ]; then ok "rollback --no-design : cohérent"; else ko "rollback --no-design incomplet"; fi

echo ""
echo "════════════════════════════════════════════════════════"
echo " 7. CARACTÈRES SPÉCIAUX DANS LE NOM DU PROJET"
echo "════════════════════════════════════════════════════════"

fresh "mon projet espace" && bash "$SCRIPT" --web --github >/dev/null 2>&1
if grep -q "mon projet espace" docs/README.md; then ok "nom avec espaces"; else ko "nom avec espaces cassé"; fi

fresh "projet-accentué-é" && bash "$SCRIPT" --web --github >/dev/null 2>&1
if grep -q "projet-accentué-é" docs/README.md; then ok "nom avec accents"; else ko "nom avec accents cassé"; fi

fresh "projet'apostrophe" && bash "$SCRIPT" --web --github >/dev/null 2>&1
if [ -f docs/README.md ]; then ok "nom avec apostrophe"; else ko "nom avec apostrophe cassé"; fi

# L'esperluette est le cas qui distingue une substitution littérale d'un
# gsub awk : dans un remplacement, & désigne le motif trouvé. Un rendu
# naïf produirait « client {{PROJET}} co ».
fresh "client & co" && bash "$SCRIPT" --web --github >/dev/null 2>&1
if head -1 design/contexte.md | grep -qxF '# Contexte Design - client & co'; then
  ok "nom avec esperluette : substitution littérale"
else
  ko "esperluette : substitution corrompue"
fi

echo ""
echo "════════════════════════════════════════════════════════"
echo " 8. CONTENU GÉNÉRÉ"
echo "════════════════════════════════════════════════════════"

fresh contenu && bash "$SCRIPT" --web --github >/dev/null 2>&1
check "docs/ : 7 fichiers" "$(find docs -type f | wc -l | tr -d ' ')" "7"
if [ -d brief ]; then ok "brief/ créé"; else ko "brief/ manquant"; fi
if [ -f brief/README.md ]; then ok "brief/README.md créé"; else ko "brief/README.md manquant"; fi
if grep -q "^## 1. Fiabilité" docs/architecture.md; then ok "6 piliers : présents"; else ko "piliers manquants"; fi
check "6 piliers exactement" "$(grep -c '^## [0-9]\.' docs/architecture.md)" "6"
check "OWASP : 10 lignes de tableau" "$(grep -c '^| A[0-9]' docs/security/owasp.md)" "10"
if grep -q "Keep a Changelog" CHANGELOG.md; then ok "CHANGELOG.md : format Keep a Changelog"; else ko "CHANGELOG.md : format absent"; fi
if grep -q "Aucune version publiée" CHANGELOG.md; then ok "CHANGELOG.md : aucune version publiée au départ"; else ko "CHANGELOG.md : contenu de départ inattendu"; fi
if grep -q "\[Non publié\]" CHANGELOG.md; then ko "CHANGELOG.md : section Non publié, modèle manuel"; else ok "CHANGELOG.md : pas de section Non publié"; fi
if grep -q "0001-utiliser-les-adr.md" docs/adr/README.md; then ok "index ADR : lien vers 0001"; else ko "index ADR incomplet"; fi
# Les dossiers en point sont invisibles à un `ls` : leur raison d'être doit
# être écrite quelque part dans le projet, pas seulement dans la sortie du
# script, qui disparaît au premier scroll.
if grep -q '`.ci/`' docs/README.md; then ok "docs/README.md explique .ci/"; else ko ".ci/ non documenté dans le projet généré"; fi
if grep -q 'changelog.sh --titre' docs/README.md; then ok "docs/README.md montre le contrôle du titre en local"; else ko "contrôle du titre non documenté"; fi
# Le fichier de réglages commité arrive vide : sans explication, il passe pour
# un placeholder. Ce qu'il faut dire, c'est que le fichier .local est ignoré
# par git et que c'est là qu'atterrit une permission accordée à la volée -
# donc qu'elle ne profite à personne d'autre tant qu'on ne la recopie pas.
if grep -q '`.claude/`' docs/README.md; then ok "docs/README.md explique .claude/"; else ko ".claude/ non documenté dans le projet généré"; fi
if grep -q 'settings.local.json' docs/README.md; then ok "docs/README.md distingue les deux fichiers de réglages"; else ko "le fichier local n'est pas expliqué"; fi

# AGENTS.md fait voyager les règles avec le projet. Sans lui, un dépôt cloné
# arrive avec des fichiers de suivi vides et aucune indication de quand les
# remplir - la règle reste sur la machine de celui qui a créé le projet.
if [ -f AGENTS.md ]; then ok "AGENTS.md créé"; else ko "AGENTS.md manquant"; fi
if [ -f CLAUDE.md ]; then ok "CLAUDE.md créé (pont)"; else ko "CLAUDE.md manquant"; fi
if grep -qx '@AGENTS.md' CLAUDE.md; then ok "le pont importe bien AGENTS.md"; else ko "import @AGENTS.md absent"; fi
check "le pont ne contient qu'un import" "$(grep -cvE '^\s*$|^<!--|^-->|^[^@<]' CLAUDE.md)" "1"
if grep -q '{{PROJET}}' AGENTS.md; then ko "AGENTS.md : marqueur non substitué"; else ok "AGENTS.md : marqueur substitué"; fi

# Les trois blocs attendus. Les interdits comptent autant que les règles :
# sans eux, un agent zélé coche des lignes OWASP invérifiables.
if grep -q 'Déclencheurs' AGENTS.md; then ok "AGENTS.md : déclencheurs présents"; else ko "déclencheurs absents"; fi
if grep -q 'Interdits' AGENTS.md; then ok "AGENTS.md : interdits présents"; else ko "interdits absents"; fi
if grep -q 'sans pointer un fichier réel' AGENTS.md; then ok "AGENTS.md : interdit OWASP explicite"; else ko "interdit OWASP absent"; fi
if grep -q 'brief/' AGENTS.md; then ok "AGENTS.md : amorçage depuis brief/"; else ko "amorçage absent"; fi

# Les conventions git. Une session qui s'interdit de supposer un nom de
# branche bloque au premier commit tant que rien ne l'écrit : c'est chaque
# valeur qui débloque un geste, pas le titre de la section. D'où une
# assertion par valeur, et non un seul grep sur « ## Git ».
section_git=$(awk '/^## Git$/ { f=1; next } /^## / { f=0 } f' AGENTS.md)
if [ -n "$section_git" ]; then ok "AGENTS.md : section Git présente"; else ko "section Git absente"; fi
if printf '%s' "$section_git" | grep -q 'intégration.*`main`'; then ok "AGENTS.md : main comme branche d'intégration"; else ko "branche d'intégration non nommée"; fi
if printf '%s' "$section_git" | grep -q 'jamais'; then ok "AGENTS.md : interdit de développer sur l'intégration"; else ko "rien n'interdit de développer sur main"; fi
if printf '%s' "$section_git" | grep -q '`type/description`'; then ok "AGENTS.md : forme du nom de branche"; else ko "forme du nom de branche absente"; fi
manquants=""
for t in feat fix docs refactor test chore; do
  printf '%s' "$section_git" | grep -q "\`$t\`" || manquants="$manquants $t"
done
if [ -z "$manquants" ]; then ok "AGENTS.md : les six types de branche listés"; else ko "AGENTS.md : types de branche absents :$manquants"; fi
if printf '%s' "$section_git" | grep -q 'feat/12-carte-pays'; then ok "AGENTS.md : exemple avec numéro d'issue"; else ko "place du numéro d'issue non montrée"; fi
if printf '%s' "$section_git" | grep -q '`.claude/worktrees/`'; then ok "AGENTS.md : emplacement des worktrees"; else ko "emplacement des worktrees absent"; fi
if printf '%s' "$section_git" | grep -qF 'git push -u origin main'; then ok "AGENTS.md : main seule au premier push"; else ko "AGENTS.md : premier push non cadré"; fi

# Commités : c'est tout l'intérêt, ils doivent survivre au clone.
if git check-ignore -q AGENTS.md 2>/dev/null; then ko "AGENTS.md ignoré par git"; else ok "AGENTS.md non ignoré"; fi
if grep -q "$(date +%Y-%m-%d)" docs/architecture.md; then ok "date du jour injectée"; else ko "date absente"; fi
if grep -q "NNNN - Titre" docs/adr/0000-template.md; then ok "template ADR non substitué"; else ko "template ADR altéré"; fi
if ! grep -qE 'npm|bun|yarn|tailwind|src/' docs/*.md design/*.md; then ok "aucune techno codée en dur"; else ko "techno codée en dur"; fi
if printf '%s' "$(cat .gitattributes)" | grep -q 'eol=lf'; then ok ".gitattributes : eol=lf"; else ko ".gitattributes incorrect"; fi
if ! grep -rlP '\r' docs design 2>/dev/null | grep -q .; then ok "fichiers générés en LF"; else ko "CRLF détecté"; fi

echo ""
echo "════════════════════════════════════════════════════════"
echo " 9. GIT"
echo "════════════════════════════════════════════════════════"

fresh git-commit && bash "$SCRIPT" --web --github >/dev/null 2>&1

if git ls-files | grep -qx 'design/maquettes/.gitkeep'; then ok "design/maquettes/ commité via .gitkeep"; else ko ".gitkeep absent du commit"; fi
if git ls-files | grep -q '.claude/settings.json'; then ok "settings.json commité"; else ko "settings.json non commité"; fi
if git ls-files | grep -qx 'CHANGELOG.md'; then ok "CHANGELOG.md commité"; else ko "CHANGELOG.md non commité"; fi
check "commit initial : 20 fichiers" "$(git ls-files | wc -l | tr -d ' ')" "20"

# Les modèles supposent main (check-changelog.sh, docs/README.md). Sans
# branche précisée, git init suit init.defaultBranch, et à défaut master : le
# projet naissait sur une branche que sa propre doc ne nomme pas. On force
# master en config pour que le test ne dépende pas de la machine qui le lance.
fresh git-branche && GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=init.defaultBranch GIT_CONFIG_VALUE_0=master \
  bash "$SCRIPT" --web --github >/dev/null 2>&1
check "branche initiale : main, quelle que soit la config git" "$(git symbolic-ref --short HEAD)" "main"
echo '{}' > .claude/settings.local.json
if git check-ignore -q .claude/settings.local.json; then ok "settings.local.json ignoré"; else ko "settings.local.json suivi (mauvais)"; fi
mkdir -p design/maquettes && echo "<html>" > design/maquettes/ecran.html
if git check-ignore -q design/maquettes/ecran.html; then ko "maquettes ignorées (mauvais)"; else ok "maquettes suivies par git"; fi
if git check-ignore -q .claude/settings.json; then ko ".claude/settings.json ignoré (mauvais)"; else ok ".claude/settings.json non ignoré"; fi
echo "cahier des charges" > brief/specs.md
if git check-ignore -q brief/specs.md; then ok "brief/ ignoré par git"; else ko "brief/ suivi (mauvais)"; fi
if git ls-files | grep -q 'brief/'; then ko "brief/ présent dans le commit"; else ok "brief/ absent du commit"; fi
if [ -f brief/README.md ]; then ok "brief/README.md sur le disque malgré l'ignore"; else ko "brief/README.md absent"; fi

# git add ciblé : les fichiers étrangers ne doivent pas entrer dans le commit
# Le .env porte une valeur volontairement factice : l'assertion ne regarde que
# les noms de fichiers, jamais leur contenu. Pas de chaîne évoquant un secret
# ici - elle ferait réagir un scanner et arrêterait un relecteur pour rien.
fresh git-etrangers
echo "CLE=valeur-bidon" > .env; echo "brouillon" > notes.txt
mkdir -p src && echo "x" > src/vieux.js
bash "$SCRIPT" --web --github >/dev/null 2>&1
if git ls-files | grep -qE '\.env|notes\.txt|vieux\.js'; then ko "fichier étranger commité"; else ok "aucun fichier étranger commité"; fi
check "commit ciblé : 20 fichiers" "$(git ls-files | wc -l | tr -d ' ')" "20"

fresh git-gitignore-pre && printf 'node_modules/\n' > .gitignore
bash "$SCRIPT" --web --github >/dev/null 2>&1
if git ls-files | grep -qx '.gitignore'; then ok ".gitignore préexistant modifié : commité"; else ko ".gitignore absent du commit"; fi

fresh git-rien-de-neuf && bash "$SCRIPT" --web --github >/dev/null 2>&1 && rm -rf .git
out=$(bash "$SCRIPT" --web --github 2>&1); rc=$?
check "tout préexiste, dépôt absent : pas d'échec" "$rc" "0"
if echo "$out" | grep -q "rien de neuf"; then ok "message explicite si rien à commiter"; else ko "message manquant"; fi

# Dans un git worktree, .git n'est pas un dossier mais un fichier d'une ligne
# pointant vers le dépôt principal. Le garde testait -d : il ne le reconnaissait
# pas, se croyait dans un dossier vierge, et posait un « init: structure projet
# - <nom du worktree> » sur la branche de feature. Le CLAUDE.md global impose
# une worktree par feature, donc c'est le cas courant, pas le cas limite.
fresh wt-depot && git init -q . && echo x > f.txt && git add . >/dev/null 2>&1 && git commit -qm "base"
if git worktree add -q ../wt-arbre -b feature 2>/dev/null; then
  cd ../wt-arbre || exit 1
  if [ -f .git ]; then ok "worktree : .git est bien un fichier, pas un dossier"; else ko "worktree non représentatif"; fi
  avant=$(git rev-list --count HEAD)
  out=$(bash "$SCRIPT" --web --github 2>&1)
  check "worktree : aucun commit ajouté" "$(git rev-list --count HEAD)" "$avant"
  if git log --oneline | grep -q 'init: structure projet'; then ko "worktree : commit init posé sur la branche de feature"; else ok "worktree : aucun commit init parasite"; fi
  if echo "$out" | grep -q "repo déjà existant"; then ok "worktree : dépôt existant reconnu"; else ko "worktree pris pour un dossier vierge"; fi
  if [ -f design/contexte.md ]; then ok "worktree : la structure est créée quand même"; else ko "rien créé dans la worktree"; fi
  if grep -q 'wt-depot' AGENTS.md; then ok "worktree : {{PROJET}} porte le nom du dépôt"; else ko "worktree : nom du worktree inscrit dans AGENTS.md"; fi
  if grep -q 'wt-arbre' AGENTS.md; then ko "worktree : artefact de branche versionné"; else ok "worktree : aucun nom de branche dans les fichiers commités"; fi
  for f in docs/README.md design/contexte.md brief/README.md; do
    if grep -q 'wt-arbre' "$f"; then ko "worktree : nom de branche dans $f"; else ok "worktree : $f porte le bon nom"; fi
  done
  if echo "$out" | grep -q "worktree détecté"; then ok "worktree : la provenance du nom est dite"; else ko "provenance silencieuse"; fi
  out=$(bash "$SCRIPT" --web --github --simuler 2>&1)
  if echo "$out" | grep -q "repo déjà existant"; then ok "worktree : la simulation le dit aussi"; else ko "simulation : worktree pris pour un dossier vierge"; fi
else
  saute "git worktree indisponible"
fi


# Un sous-dossier de dépôt n'est pas un worktree : git y rend --git-dir en
# absolu et --git-common-dir en relatif alors qu'ils désignent le même .git.
# Comparer les chaînes plutôt que les chemins résolus renommerait le projet
# là où il n'y a rien à corriger.
fresh sous-dossier && git init -q . && mkdir -p apps/web
cd apps/web || exit 1
out=$(bash "$SCRIPT" --web --github 2>&1)
if echo "$out" | grep -q "🚀 Init - web"; then ok "sous-dossier : nom du dossier, comportement inchangé"; else ko "sous-dossier pris pour un worktree"; fi
if echo "$out" | grep -q "worktree détecté"; then ko "sous-dossier : faux positif worktree"; else ok "sous-dossier : aucune détection de worktree"; fi
echo ""
echo "════════════════════════════════════════════════════════"
echo " 10. PROTECTION DU CHANGELOG"
echo "════════════════════════════════════════════════════════"

# --- GitHub, le défaut -------------------------------------------------------
fresh chg-github && out=$(bash "$SCRIPT" --web --github 2>&1)
WF=.github/workflows/changelog.yml
if [ -f changelog.sh ]; then ok "--web --github : changelog.sh créé à la racine"; else ko "changelog.sh manquant"; fi
if [ ! -e .ci/check-changelog.sh ]; then ok "--web --github : plus de .ci/check-changelog.sh"; else ko ".ci/check-changelog.sh encore généré"; fi
if [ -f .github/pull_request_template.md ]; then ok "--web --github : template PR créé"; else ko "template PR manquant"; fi
if [ -f "$WF" ]; then ok "--web --github : workflow créé"; else ko "workflow manquant"; fi
if [ ! -d .gitlab ]; then ok "--web --github : aucun .gitlab/"; else ko "--web --github : .gitlab/ créé à tort"; fi
if [ ! -f .gitlab-ci.yml ]; then ok "--web --github : aucun .gitlab-ci.yml"; else ko "--web --github : .gitlab-ci.yml créé à tort"; fi
if grep -q "fetch-depth: 0" "$WF"; then ok "workflow : fetch-depth 0"; else ko "fetch-depth manquant, tags et base de fusion absents du clone"; fi
if grep -qF 'bash changelog.sh --verifier' "$WF"; then ok "workflow : CHANGELOG comparé à l'historique"; else ko "workflow sans --verifier"; fi
# Le titre est écrit par l'auteur de la PR : il passe par l'environnement,
# jamais par une interpolation ${{ }} dans la commande, qui l'exécuterait.
if grep -qF 'PR_TITLE: ${{ github.event.pull_request.title }}' "$WF" && grep -qF -- '--titre "$PR_TITLE"' "$WF"; then ok "workflow : titre contrôlé, passé par env"; else ko "workflow : contrôle du titre absent"; fi
if grep -qE 'run:.*github\.event\.pull_request\.title' "$WF"; then ko "workflow : titre interpolé dans run:"; else ok "workflow : titre jamais interpolé dans run:"; fi
if grep -qF -- '--plage "$AVANT" "$APRES"' "$WF" && grep -qF 'branches: [main]' "$WF"; then ok "workflow : filet sur les commits poussés sur main"; else ko "workflow : commits de main non contrôlés"; fi
if grep -rq "skip-changelog" .github docs AGENTS.md; then ko "skip-changelog encore mentionné"; else ok "aucune mention de skip-changelog"; fi
if grep -qF 'merge=union' .gitattributes; then ko "--web --github : merge=union encore déclaré"; else ok "--web --github : aucun merge=union"; fi
if grep -q '^| Fusion | Squash uniquement' AGENTS.md; then ok "AGENTS.md : fusion en squash"; else ko "AGENTS.md : stratégie de fusion absente"; fi
if grep -q '^## Publier une version' AGENTS.md; then ok "AGENTS.md : procédure de release"; else ko "AGENTS.md : procédure de release absente"; fi
# Sans --verify-tag, gh crée le tag manquant sur la branche par défaut.
if grep -q 'gh release create vx.y.z --verify-tag' AGENTS.md; then ok "AGENTS.md : Release, tag vérifié"; else ko "AGENTS.md : Release absente ou sans --verify-tag"; fi
if grep -q 'Titre de la PR au format `type: sujet`' .github/pull_request_template.md; then ok "template PR : le titre est la ligne du CHANGELOG"; else ko "template PR : rappel du titre absent"; fi
if echo "$out" | grep -q "tient son CHANGELOG"; then ko "projet neuf : avertissement v2 à tort"; else ok "projet neuf : aucun avertissement v2"; fi

# --- GitLab ------------------------------------------------------------------
fresh chg-gitlab && bash "$SCRIPT" --web --gitlab >/dev/null 2>&1
if [ -f changelog.sh ]; then ok "--gitlab : changelog.sh créé"; else ko "changelog.sh manquant"; fi
if [ ! -e .ci/check-changelog.sh ]; then ok "--gitlab : plus de .ci/check-changelog.sh"; else ko ".ci/check-changelog.sh encore généré"; fi
if [ -f .gitlab/merge_request_templates/Default.md ]; then ok "--gitlab : template MR créé"; else ko "template MR manquant"; fi
if grep -qF -- '--titre "$CI_MERGE_REQUEST_TITLE"' .gitlab-ci.yml; then ok "gitlab-ci : titre de MR contrôlé"; else ko "gitlab-ci : titre non contrôlé"; fi
if grep -qF -- '--plage "$CI_COMMIT_BEFORE_SHA" "$CI_COMMIT_SHA"' .gitlab-ci.yml && grep -qF '$CI_DEFAULT_BRANCH' .gitlab-ci.yml; then ok "gitlab-ci : filet sur la branche par défaut"; else ko "gitlab-ci : commits poussés non contrôlés"; fi
if grep -q 'Titre de la MR au format `type: sujet`' .gitlab/merge_request_templates/Default.md; then ok "template MR : le titre est la ligne du CHANGELOG"; else ko "template MR : rappel du titre absent"; fi
if grep -rq "skip-changelog" .gitlab .gitlab-ci.yml; then ko "gitlab : skip-changelog encore mentionné"; else ok "gitlab : aucune mention de skip-changelog"; fi
if [ -f .gitlab-ci.yml ]; then ok "--gitlab : .gitlab-ci.yml créé"; else ko ".gitlab-ci.yml manquant"; fi
if grep -q "check-adr.sh" .gitlab-ci.yml; then ok "gitlab-ci : job ADR"; else ko "gitlab-ci sans job ADR"; fi
if [ ! -d .github ]; then ok "--gitlab : aucun .github/"; else ko "--gitlab : .github/ créé à tort"; fi
if grep -q "GIT_DEPTH: 0" .gitlab-ci.yml; then ok "gitlab-ci : GIT_DEPTH 0"; else ko "GIT_DEPTH manquant, clone superficiel"; fi
if grep -q "merge_request_event" .gitlab-ci.yml; then ok "gitlab-ci : limité aux MR"; else ko "règle merge_request_event absente"; fi

# --- --no-docs : rien à protéger ---------------------------------------------
fresh chg-nodocs && out=$(bash "$SCRIPT" --no-docs --gitlab 2>&1)
if [ ! -d .ci ]; then ok "--no-docs : aucun .ci/"; else ko "--no-docs : .ci/ créé quand même"; fi
if [ ! -d .github ]; then ok "--no-docs : aucun .github/"; else ko "--no-docs : .github/ créé quand même"; fi
if [ ! -d .gitlab ]; then ok "--no-docs : aucun .gitlab/"; else ko "--no-docs : .gitlab/ créé quand même"; fi
if [ ! -e changelog.sh ]; then ok "--no-docs : aucun changelog.sh"; else ko "--no-docs : changelog.sh créé sans CHANGELOG"; fi
if echo "$out" | grep -q -- "--github/--gitlab sans effet"; then ok "--gitlab sans docs : signalé"; else ko "combinaison ignorée en silence"; fi

# --- changelog.sh, en conditions réelles -------------------------------------
# Le script est le seul élément commun aux deux forges : s'il est faux, les
# deux CI le sont. Testé dans les deux sens plutôt que sur sa seule présence.
fresh chg-fonctionnel && bash "$SCRIPT" --web --github >/dev/null 2>&1
if cmp -s changelog.sh "$DEPOT/changelog.sh"; then ok "changelog.sh généré identique à celui du dépôt"; else ko "changelog.sh généré diverge de celui du dépôt"; fi
bash changelog.sh --verifier >/dev/null 2>&1
check "projet neuf : CHANGELOG.md à jour sans régénération" "$?" "0"

# Le titre de PR devient la ligne du CHANGELOG : un type inconnu l'y ferait
# disparaître sans bruit, d'où un refus à l'ouverture de la PR.
for t in "feat: export CSV" "fix(api): délai" "feat(api)!: nouveau contrat" "release: 1.0.0" "init: structure" "docs: guide" "test: cas limite" "ci: job" "chore: outillage" "security: jeton expiré refusé"; do
  bash changelog.sh --titre "$t" >/dev/null 2>&1
  check "--titre accepte « $t »" "$?" "0"
done
for t in "Ajouter un export" "Feat: export" "feat:export" "feat: " "" "wip"; do
  bash changelog.sh --titre "$t" >/dev/null 2>&1
  check "--titre refuse « $t »" "$?" "1"
done

# --plage : le filet après fusion, sur les commits qu'une poussée apporte.
AVANT=$(git rev-parse HEAD)
echo "x" > app.js && git add app.js && git commit -qm "feat: export CSV"
bash changelog.sh --plage "$AVANT" HEAD >/dev/null 2>&1
check "--plage : commits typés acceptés" "$?" "0"
echo "y" > b.js && git add b.js && git commit -qm "Ajouter b"
out=$(bash changelog.sh --plage "$AVANT" HEAD 2>&1); rc=$?
check "--plage : un commit sans type refuse la plage" "$rc" "1"
if echo "$out" | grep -q "Ajouter b"; then ok "--plage : le commit fautif est nommé"; else ko "--plage : commit fautif non nommé"; fi
# Première poussée d'une branche : le SHA « avant » est nul, seul le dernier
# commit est contrôlé.
bash changelog.sh --plage 0000000000000000000000000000000000000000 HEAD >/dev/null 2>&1
check "--plage : SHA nul, dernier commit contrôlé" "$?" "1"
echo "z" > c.js && git add c.js && git commit -qm "fix: c"
bash changelog.sh --plage 0000000000000000000000000000000000000000 HEAD >/dev/null 2>&1
check "--plage : SHA nul, dernier commit typé accepté" "$?" "0"

# Fusion en squash : les commits de branche disparaissent, le titre reste.
BR=$(git branch --show-current)
git checkout -q -b feat/panier
echo "1" > panier.js && git add panier.js && git commit -qm "wip"
echo "2" >> panier.js && git commit -qam "wip encore"
git checkout -q "$BR" && git merge -q --squash feat/panier >/dev/null 2>&1
git commit -qm "feat: panier persistant (#3)"

# Release : le tag rend le fichier périmé, une régénération le remet à jour,
# et le commit de régénération ne s'inscrit pas lui-même.
git tag v0.1.0
bash changelog.sh --verifier >/dev/null 2>&1
check "release : le tag rend le CHANGELOG périmé" "$?" "1"
bash changelog.sh >/dev/null 2>&1
if grep -q '^## \[0.1.0\] - ' CHANGELOG.md; then ok "release : section 0.1.0 engendrée"; else ko "release : section absente"; fi
if grep -qxF -- '- panier persistant (#3)' CHANGELOG.md; then ok "squash : le titre de PR devient la ligne"; else ko "squash : titre de PR absent"; fi
if grep -q 'wip' CHANGELOG.md; then ko "squash : un commit de branche a fuité"; else ok "squash : commits de branche absents"; fi
if grep -q 'Ajouter b' CHANGELOG.md; then ko "commit sans type inscrit"; else ok "commit sans type absent du CHANGELOG, d'où les contrôles"; fi
if grep -q 'structure' CHANGELOG.md; then ko "commit init: inscrit"; else ok "commit init: hors CHANGELOG"; fi
git add CHANGELOG.md && git commit -qm "docs: CHANGELOG v0.1.0"
bash changelog.sh --verifier >/dev/null 2>&1
check "release : CHANGELOG à jour après régénération" "$?" "0"

# Un projet v2 relancé : la relance additive pose changelog.sh à côté de
# l'ancien dispositif. Le script doit le dire, en simulation comme en vrai.
fresh chg-v2 && mkdir -p .ci && : > .ci/check-changelog.sh
out=$(bash "$SCRIPT" --web --github --simuler 2>&1)
if echo "$out" | grep -q "tient son CHANGELOG"; then ok "projet v2 : signalé en simulation"; else ko "projet v2 : non signalé en simulation"; fi
out=$(bash "$SCRIPT" --web --github 2>&1)
if echo "$out" | grep -q "tient son CHANGELOG"; then ok "projet v2 : signalé à la relance"; else ko "projet v2 : non signalé à la relance"; fi
if [ -f .ci/check-changelog.sh ]; then ok "projet v2 : check-changelog.sh conservé"; else ko "projet v2 : fichier existant retiré"; fi

# --- check-adr.sh, en conditions réelles -------------------------------------
# Les trois réponses possibles à la question du template, plus le « Oui »
# honoré. Sans ces cas, une regex trop large ou trop stricte passerait.
fresh adr-ci && bash "$SCRIPT" --web --github >/dev/null 2>&1
if [ -f .ci/check-adr.sh ]; then ok "check-adr.sh créé"; else ko "check-adr.sh manquant"; fi
# Une consigne ne se teste pas dans son effet, seulement dans sa présence :
# ce cas garde qu'elle arrive dans le projet généré, au bon moment.
if grep -q "^| Avant d'ouvrir une PR | proposer à l'humain Oui ou Non" AGENTS.md; then ok "AGENTS.md : Oui/Non proposé avant la PR"; else ko "consigne Oui/Non absente d'AGENTS.md"; fi
# Les signaux ne lisent que les chemins : l'angle mort doit être dit à ceux
# qui tranchent, l'agent et l'humain.
if grep -q "^| Avant d'ouvrir une PR |.*Lire le contenu du diff, pas seulement ses chemins" AGENTS.md; then ok "AGENTS.md : lire le contenu du diff"; else ko "AGENTS.md : angle mort des chemins non dit"; fi
if grep -q "Elle ne lit que les chemins du diff" .github/pull_request_template.md; then ok "template de PR : angle mort des chemins dit"; else ko "template de PR : angle mort non dit"; fi
if grep -q "check-adr.sh" .github/workflows/changelog.yml; then ok "workflow : étape ADR"; else ko "workflow sans étape ADR"; fi
if grep -q "edited" .github/workflows/changelog.yml; then ok "workflow : relancé quand la description change"; else ko "workflow aveugle aux cases cochées après coup"; fi
BR=$(git branch --show-current)
git checkout -q -b feat/adr
echo "x" > app.js && git add app.js && git commit -qm "feat: sans adr"
PR_BODY="rien" bash .ci/check-adr.sh "$BR" >/dev/null 2>&1
check "check-adr : échoue sans réponse" "$?" "1"
PR_BODY=$'- [x] Non\n- [x] Oui, un ADR' bash .ci/check-adr.sh "$BR" >/dev/null 2>&1
check "check-adr : échoue avec deux réponses" "$?" "1"
PR_BODY=$'- [x] Non\r\n- [ ] Oui, un ADR' bash .ci/check-adr.sh "$BR" >/dev/null 2>&1
check "check-adr : Non passe, CRLF compris" "$?" "0"
PR_BODY=$'- [ ] Non\n- [X] Oui, un ADR' bash .ci/check-adr.sh "$BR" >/dev/null 2>&1
check "check-adr : Oui sans ADR échoue" "$?" "1"
bash docs/adr/nouvel-adr.sh "Utiliser Postgres" >/dev/null 2>&1
git add docs/adr && git commit -qm "docs: adr"
PR_BODY=$'- [ ] Non\n- [X] Oui, un ADR' bash .ci/check-adr.sh "$BR" >/dev/null 2>&1
check "check-adr : Oui avec ADR passe" "$?" "0"
# Retoucher un ADR existant n'en écrit pas un nouveau : « Oui » doit échouer.
git checkout -q "$BR" && git checkout -q -b feat/adr-retouche
echo "retouche" >> docs/adr/0001-utiliser-les-adr.md
git commit -qam "docs: retouche adr"
PR_BODY=$'- [ ] Non\n- [x] Oui, un ADR' bash .ci/check-adr.sh "$BR" >/dev/null 2>&1
check "check-adr : Oui avec un ADR seulement modifié échoue" "$?" "1"

# --- check-adr.sh : les signaux qui refusent un « Non » -----------------------
# Chaque signal sur sa propre branche, pour qu'un échec désigne sa cause.
NON=$'- [x] Non\n- [ ] Oui, un ADR'
signal() { git checkout -q "$BR" && git checkout -q -b "$1"; }
signal sig/deps
echo '{"dependencies":{"x":"1"}}' > package.json && git add package.json && git commit -qm "feat: dep"
PR_BODY="$NON" bash .ci/check-adr.sh "$BR" >/dev/null 2>&1
check "check-adr : Non avec dépendance échoue" "$?" "1"
PR_BODY="$NON" PR_LABELS="bug,adr-non-structurant" bash .ci/check-adr.sh "$BR" >/dev/null 2>&1
check "check-adr : label adr-non-structurant lève le signal" "$?" "0"
PR_BODY="$NON" PR_LABELS="adr-non-structurant-bis" bash .ci/check-adr.sh "$BR" >/dev/null 2>&1
check "check-adr : label voisin sans effet" "$?" "1"
signal sig/lock
echo '{}' > package-lock.json && git add package-lock.json && git commit -qm "chore: lock"
PR_BODY="$NON" bash .ci/check-adr.sh "$BR" >/dev/null 2>&1
check "check-adr : fichier de verrou seul, Non passe" "$?" "0"
signal sig/migration
mkdir -p db/migrations && echo "create table t();" > db/migrations/001_init.sql
git add db && git commit -qm "feat: migration"
PR_BODY="$NON" bash .ci/check-adr.sh "$BR" >/dev/null 2>&1
check "check-adr : Non avec migration échoue" "$?" "1"
signal sig/module-base
mkdir -p src/compte && echo "a" > src/compte/a.js && git add src && git commit -qm "feat: compte"
git checkout -q -b sig/module-existant
echo "b" > src/compte/b.js && git add src && git commit -qm "feat: compte b"
PR_BODY="$NON" bash .ci/check-adr.sh sig/module-base >/dev/null 2>&1
check "check-adr : fichier dans un module existant, Non passe" "$?" "0"
mkdir -p src/paiement && echo "p" > src/paiement/p.js && git add src && git commit -qm "feat: paiement"
PR_BODY="$NON" bash .ci/check-adr.sh sig/module-base >/dev/null 2>&1
check "check-adr : Non avec nouveau module échoue" "$?" "1"

# --- check-adr.sh : .ci/adr-signaux.txt --------------------------------------
# Les motifs du projet s'ajoutent aux défauts. Une ligne sans motif ne doit
# pas devenir une alternative vide qui refuserait tous les « Non ».
if [ -f .ci/adr-signaux.txt ]; then ok "adr-signaux.txt livré"; else ko "adr-signaux.txt manquant"; fi
if grep -qvE '^[[:space:]]*(#|$)' .ci/adr-signaux.txt; then ko "adr-signaux.txt livré avec une ligne active"; else ok "adr-signaux.txt livré sans ligne active"; fi
signal sig/config
mkdir -p features/panier && echo "p" > features/panier/p.dart
echo "x" > deps.edn && git add features deps.edn && git commit -qm "feat: config"
PR_BODY="$NON" bash .ci/check-adr.sh "$BR" >/dev/null 2>&1
check "adr-signaux : sans config, racine et manifeste inconnus passent" "$?" "0"
printf 'module features\r\n' > .ci/adr-signaux.txt
PR_BODY="$NON" bash .ci/check-adr.sh "$BR" >/dev/null 2>&1
check "adr-signaux : racine de module ajoutée, CRLF compris" "$?" "1"
printf 'dependance ^deps\\.edn$\n' > .ci/adr-signaux.txt
PR_BODY="$NON" bash .ci/check-adr.sh "$BR" >/dev/null 2>&1
check "adr-signaux : motif de dépendance ajouté" "$?" "1"
printf 'dependance\nschema\ninconnu x\n' > .ci/adr-signaux.txt
out=$(PR_BODY="$NON" bash .ci/check-adr.sh "$BR" 2>&1); rc=$?
check "adr-signaux : lignes sans motif ignorées" "$rc" "0"
if echo "$out" | grep -q "type inconnu"; then ok "adr-signaux : type inconnu signalé"; else ko "type inconnu ignoré en silence"; fi
git checkout -q .ci/adr-signaux.txt

# --- fichiers CI commités ----------------------------------------------------
fresh chg-commit && bash "$SCRIPT" --web --github >/dev/null 2>&1
if git ls-files | grep -qx 'changelog.sh'; then ok "changelog.sh commité"; else ko "changelog.sh non commité"; fi
if git ls-files | grep -qx '.github/workflows/changelog.yml'; then ok "workflow commité"; else ko "workflow non commité"; fi
if git ls-files | grep -qx '.gitattributes'; then ok ".gitattributes commité"; else ko ".gitattributes non commité"; fi

echo ""
echo "════════════════════════════════════════════════════════"
echo " 11. OWASP : IDEMPOTENCE PAR SECTION"
echo "════════════════════════════════════════════════════════"

owasp_web()    { grep -c '^| A[0-9]' docs/security/owasp.md; }
owasp_mobile() { grep -c '^| M[0-9]' docs/security/owasp.md; }

# --- accumulation dans les deux sens ----------------------------------------
fresh ow-accum && bash "$SCRIPT" --web --github >/dev/null 2>&1
check "--web --github : 10 lignes web"        "$(owasp_web)"    "10"
check "--web --github : aucune ligne mobile"  "$(owasp_mobile)" "0"
bash "$SCRIPT" --mobile --github --github >/dev/null 2>&1
check "+ --mobile : web conservé"     "$(owasp_web)"    "10"
check "+ --mobile : mobile ajouté"    "$(owasp_mobile)" "10"

fresh ow-inverse && bash "$SCRIPT" --mobile --github --github >/dev/null 2>&1
check "--mobile seul : aucune ligne web" "$(owasp_web)" "0"
bash "$SCRIPT" --web --github >/dev/null 2>&1
check "ordre inverse : mobile conservé" "$(owasp_mobile)" "10"
check "ordre inverse : web ajouté"      "$(owasp_web)"    "10"

# --- aucun doublon, quel que soit le nombre de relances ----------------------
fresh ow-relances && bash "$SCRIPT" --web --github >/dev/null 2>&1
bash "$SCRIPT" --web --github >/dev/null 2>&1
bash "$SCRIPT" --mobile --github --github >/dev/null 2>&1
bash "$SCRIPT" --mobile --github --github >/dev/null 2>&1
check "4 relances : toujours 10 lignes web"    "$(owasp_web)"    "10"
check "4 relances : toujours 10 lignes mobile" "$(owasp_mobile)" "10"
check "4 relances : un seul titre ## Web"      "$(grep -c '^## Web - ' docs/security/owasp.md)"    "1"
check "4 relances : un seul titre ## Mobile"   "$(grep -c '^## Mobile - ' docs/security/owasp.md)" "1"
check "4 relances : un seul bloc ## Notes"     "$(grep -c '^## Notes$' docs/security/owasp.md)"    "1"

# --- structure du fichier ----------------------------------------------------
fresh ow-structure && bash "$SCRIPT" --web --github >/dev/null 2>&1 && bash "$SCRIPT" --mobile --github --github >/dev/null 2>&1
if head -1 docs/security/owasp.md | grep -qx '# Sécurité - OWASP'; then ok "titre principal neutre"; else ko "titre principal encore lié à un référentiel"; fi
# Les checklists doivent précéder le séparateur, les notes le suivre.
sep=$(grep -n '^---$' docs/security/owasp.md | head -1 | cut -d: -f1)
mob=$(grep -n '^## Mobile - ' docs/security/owasp.md | cut -d: -f1)
notes=$(grep -n '^## Notes$' docs/security/owasp.md | cut -d: -f1)
if [ "$mob" -lt "$sep" ]; then ok "sections insérées avant le séparateur"; else ko "section après le séparateur"; fi
if [ "$notes" -gt "$sep" ]; then ok "## Notes reste en fin de fichier"; else ko "## Notes déplacé"; fi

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

fresh ow-migration && ancien_fichier && bash "$SCRIPT" --mobile --github --github >/dev/null 2>&1
if grep -qF '| A01 | Broken Access Control (inclut SSRF) | fait | apps/backend/src/auth/guard.ts |' docs/security/owasp.md; then
  ok "migration : ligne remplie intacte"
else
  ko "migration : ligne remplie altérée"
fi
if grep -qF 'Exception assumée sur A07 : SSO prévu en phase 2.' docs/security/owasp.md; then
  ok "migration : notes intactes"
else
  ko "migration : notes perdues"
fi
if head -1 docs/security/owasp.md | grep -qx '# Sécurité - OWASP'; then ok "migration : titre normalisé"; else ko "migration : titre non normalisé"; fi
check "migration : titre ## Web inséré" "$(grep -c '^## Web - ' docs/security/owasp.md)" "1"
check "migration : mobile ajouté"       "$(owasp_mobile)" "10"
check "migration : web toujours à 2 lignes" "$(owasp_web)" "2"

# --- titre retouché par l'utilisateur : jamais réécrit ----------------------
fresh ow-titre-perso && ancien_fichier
reecrire docs/security/owasp.md 'NR==1 { print "# Sécurité — OWASP Top 10:2025 (backend uniquement)"; next } { print }'
bash "$SCRIPT" --mobile --github --github >/dev/null 2>&1
if head -1 docs/security/owasp.md | grep -qxF '# Sécurité — OWASP Top 10:2025 (backend uniquement)'; then
  ok "titre retouché : conservé tel quel"
else
  ko "titre retouché écrasé par le script"
fi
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
if [ -f "$CHG" ]; then ok "changelog.sh présent"; else ko "changelog.sh manquant"; fi
if bash -n "$CHG" 2>/dev/null; then ok "changelog.sh : syntaxe valide"; else ko "changelog.sh : syntaxe"; fi
# Le modèle copié dans les projets et le générateur de ce dépôt sont un seul
# fichier sous deux chemins : une correction faite d'un côté seulement
# donnerait aux projets un générateur que ce dépôt ne teste plus.
if cmp -s "$CHG" "$(dirname "$SCRIPT_ABS")/templates/changelog.sh"; then ok "templates/changelog.sh identique à changelog.sh"; else ko "templates/changelog.sh diverge de changelog.sh"; fi
( cd "$BASE" && bash "$CHG" --inconnue >/dev/null 2>&1 ); rc=$?
check "changelog.sh : option inconnue refusée" "$rc" "2"

# Dépôt jouet : les commits doivent toucher de vrais fichiers. Le générateur
# écarte par pathspec les commits qui ne modifient que CHANGELOG.md, ce qui
# écarte aussi les commits vides.
fresh chg-generation
git init -q .
ecrire_et_commiter() { echo "$2" > "$2.txt"; git add "$2.txt" 2>/dev/null; git commit -qm "$1" 2>/dev/null; }
ecrire_et_commiter "feat: une nouveauté visible"  a
ecrire_et_commiter "fix: une correction utile"    b
ecrire_et_commiter "refactor(outils): réglage revu" c
ecrire_et_commiter "docs: un guide"                e
ecrire_et_commiter "test: un cas"                  f
ecrire_et_commiter "ci: un job"                    g
ecrire_et_commiter "chore: une tâche"              h
ecrire_et_commiter "security: une faille fermée"   i

# Sans tag, rien n'est publié : le fichier le dit au lieu de recopier git log.
bash "$CHG" >/dev/null 2>&1
if grep -q 'Aucune version publiée' CHANGELOG.md; then ok "sans tag : aucune version listée"; else ko "sans tag : contenu inattendu"; fi
if grep -q '^## \[' CHANGELOG.md; then ko "sans tag : une section de version est apparue"; else ok "sans tag : aucune section de version"; fi

git tag v0.1.0
bash "$CHG" >/dev/null 2>&1
if grep -q '^## \[0.1.0\] - ' CHANGELOG.md; then ok "tag posé : section de version créée"; else ko "section de version absente"; fi
if grep -qx '### Ajouté' CHANGELOG.md; then ok "génération : rubrique Ajouté"; else ko "rubrique Ajouté absente"; fi
if grep -qx '### Corrigé' CHANGELOG.md; then ok "génération : rubrique Corrigé"; else ko "rubrique Corrigé absente"; fi
if grep -qxF -- '- une nouveauté visible' CHANGELOG.md; then ok "génération : préfixe feat retiré"; else ko "préfixe non retiré"; fi
if grep -qxF -- '- réglage revu' CHANGELOG.md; then ok "génération : portée entre parenthèses reconnue"; else ko "refactor(outils) non reconnu"; fi
# docs, test, ci et chore ne changent rien pour qui utilise le projet :
# acceptés par le contrôle, absents du fichier.
for l in "un guide" "un cas" "un job" "une tâche"; do
  if grep -qxF -- "- $l" CHANGELOG.md; then ko "hors CHANGELOG inscrit : $l"; else ok "hors CHANGELOG : « $l » absent"; fi
done
# Une faille corrigée a sa rubrique, en dernier comme dans Keep a Changelog.
if grep -qxF -- '- une faille fermée' CHANGELOG.md; then ok "security : ligne inscrite"; else ko "security : ligne absente"; fi
if [ "$(grep '^### ' CHANGELOG.md | tail -1)" = "### Sécurité" ]; then ok "security : rubrique Sécurité, en dernier"; else ko "rubrique Sécurité absente ou mal placée"; fi
for r in Documentation Interne; do
  if grep -qx "### $r" CHANGELOG.md; then ko "rubrique $r encore engendrée"; else ok "rubrique $r absente"; fi
done

# Le point de tout le dispositif : un commit ordinaire après le tag ne doit
# RIEN changer à la sortie. C'est ce qui dispense de régénérer à chaque fois.
apres_tag=$(cat CHANGELOG.md)
ecrire_et_commiter "feat: travail après la version" d
bash "$CHG" >/dev/null 2>&1
check "commit après le tag : sortie inchangée" "$(cat CHANGELOG.md)" "$apres_tag"

# Idempotence : régénérer ne doit rien changer, sinon la vérification CI
# échouerait à chaque passage.
avant_chg=$(cat CHANGELOG.md); bash "$CHG" >/dev/null 2>&1
check "génération idempotente" "$(cat CHANGELOG.md)" "$avant_chg"

if bash "$CHG" --verifier >/dev/null 2>&1; then ok "vérification : à jour reconnu"; else ko "à jour non reconnu"; fi
# Sous Windows avec core.autocrlf=true, la copie de travail est en CRLF et
# l'index en LF : même contenu, aucune alerte attendue.
awk '{ printf "%s\r\n", $0 }' CHANGELOG.md > crlf.tmp && mv crlf.tmp CHANGELOG.md
if bash "$CHG" --verifier >/dev/null 2>&1; then ok "vérification : CRLF de la copie de travail ignoré"; else ko "CRLF pris pour une dérive"; fi
echo "- entrée ajoutée à la main" >> CHANGELOG.md
if bash "$CHG" --verifier >/dev/null 2>&1; then ko "dérive non détectée"; else ok "vérification : dérive détectée"; fi

# Un commit qui ne touche que CHANGELOG.md ne doit pas s'ajouter lui-même,
# sans quoi le fichier serait périmé au moment même où on le commite.
bash "$CHG" >/dev/null 2>&1
git add CHANGELOG.md 2>/dev/null && git commit -qm "docs: régénérer le CHANGELOG" 2>/dev/null
if bash "$CHG" --verifier >/dev/null 2>&1; then ok "commit changelog-only exclu de lui-même"; else ko "le commit du changelog se référence"; fi

echo ""
echo "════════════════════════════════════════════════════════"
echo " 13. COHÉRENCE VERSION / TAG"
echo "════════════════════════════════════════════════════════"

VER="$DEPOT/verifier-version.sh"
if [ -f "$VER" ]; then ok "verifier-version.sh présent"; else ko "verifier-version.sh manquant"; fi
if bash -n "$VER" 2>/dev/null; then ok "verifier-version.sh : syntaxe valide"; else ko "verifier-version.sh : syntaxe"; fi

# Dépôt jouet portant un faux init-project.sh réduit à sa ligne VERSION :
# le contrôle ne lit que celle-là, inutile d'embarquer le script entier.
scenario() {   # scenario VERSION TAG TAGUE_SUR_HEAD
  fresh "ver-$1-${2:-sans}-$3"
  git init -q .
  printf 'VERSION="%s"\n' "$1" > init-project.sh
  git add init-project.sh 2>/dev/null; git commit -qm "init" 2>/dev/null
  [ -n "$2" ] && git tag "$2"
  if [ "$3" = non ]; then echo x > b.txt; git add b.txt 2>/dev/null; git commit -qm "feat: suite" 2>/dev/null; fi
  bash "$VER" >/dev/null 2>&1
}

if scenario "1.0.0" "" oui; then ok "aucun tag : accepté"; else ko "aucun tag refusé à tort"; fi
if scenario "1.0.0" "v1.0.0" oui; then ok "commit tagué, versions égales : accepté"; else ko "égalité refusée à tort"; fi
if scenario "1.0.0" "v1.1.0" oui; then ko "divergence sur commit tagué non détectée"; else ok "commit tagué, divergence : refusée"; fi
if scenario "1.1.0" "v1.0.0" non; then ok "bump en avance du tag : accepté"; else ko "bump en avance refusé à tort"; fi
if scenario "1.0.0" "v1.2.0" non; then ko "VERSION en retard non détectée"; else ok "VERSION en retard : refusée"; fi

echo ""
echo "════════════════════════════════════════════════════════"
echo " 14. HELPER ADR"
echo "════════════════════════════════════════════════════════"

# AGENTS.md porte le déclencheur, 0000-template.md le format - entre les deux
# il y avait cinq gestes manuels, et c'est là que les ADR meurent.
fresh adr-base && bash "$SCRIPT" --web --github >/dev/null 2>&1
if [ -f docs/adr/nouvel-adr.sh ]; then ok "nouvel-adr.sh livré dans le projet"; else ko "helper non généré"; fi
if grep -q 'nouvel-adr.sh' AGENTS.md; then ok "AGENTS.md nomme la commande"; else ko "déclencheur ne mentionne pas le helper"; fi

out=$(bash docs/adr/nouvel-adr.sh "Utiliser Postgres plutôt que Mongo" 2>&1); rc=$?
check "création : code retour 0" "$rc" "0"
adr=docs/adr/0002-utiliser-postgres-plutot-que-mongo.md
if [ -f docs/adr/0002-utiliser-postgres-plutot-que-mongo.md ]; then ok "numéro suivant et slug corrects"; else ko "fichier mal nommé : $(ls docs/adr/)"; fi
if grep -qx '# 0002 - Utiliser Postgres plutôt que Mongo' "$adr"; then ok "titre substitué, accents conservés"; else ko "titre non substitué"; fi
if grep -qxF -- "- **Statut** : Proposé" "$adr"; then ok "statut ramené à Proposé"; else ko "statut non fixé"; fi
if grep -q "^- \*\*Date\*\* : $(date +%Y-%m-%d)$" "$adr"; then ok "date du jour"; else ko "date non substituée"; fi
if grep -q '^## Alternatives écartées$' "$adr"; then ok "les sections du modèle sont là"; else ko "sections perdues"; fi
if grep -q '0002-utiliser-postgres-plutot-que-mongo.md' docs/adr/README.md; then ok "ligne ajoutée à l'index"; else ko "index non mis à jour"; fi
check "index : une seule ligne ajoutée" "$(grep -c '^| \[' docs/adr/README.md)" "2"

# Le helper ne remplit rien : un ADR pré-rempli est exactement ce que
# l'interdit d'AGENTS.md proscrit - un arbitrage qui n'a pas eu lieu.
if grep -q 'Quel problème se pose' "$adr"; then ok "contenu laissé au modèle, rien d'inventé"; else ko "le helper a écrit du contenu"; fi

# Les caractères qui cassent un nom de fichier - les mêmes que la suite teste
# déjà sur les noms de projet.
bash docs/adr/nouvel-adr.sh "Élève & Cie : l'API REST" >/dev/null 2>&1
if [ -f docs/adr/0003-eleve-cie-l-api-rest.md ]; then ok "slug : accents, esperluette et apostrophe"; else ko "slug incorrect : $(find docs/adr -name "000*.md" | tail -1)"; fi
if grep -q "Élève & Cie : l'API REST" docs/adr/README.md; then ok "index : titre gardé tel quel"; else ko "titre abîmé dans l'index"; fi

# Numérotation : le modèle 0000 ne compte pas, et on suit la séquence.
bash docs/adr/nouvel-adr.sh "Quatrième" >/dev/null 2>&1
if [ -f docs/adr/0004-quatrieme.md ]; then ok "numérotation séquentielle"; else ko "numéro sauté ou répété"; fi

fresh adr-refus && bash "$SCRIPT" --web --github >/dev/null 2>&1
out=$(bash docs/adr/nouvel-adr.sh 2>&1); rc=$?
check "sans titre : refusé" "$rc" "1"
if echo "$out" | grep -q "nouvel-adr.sh \""; then ok "sans titre : usage affiché"; else ko "usage absent"; fi

out=$(bash docs/adr/nouvel-adr.sh "!!! ???" 2>&1); rc=$?
check "titre sans lettre : refusé" "$rc" "1"
check "titre sans lettre : rien créé" "$(find docs/adr -name "[0-9]*.md" | wc -l | tr -d ' ')" "2"

bash docs/adr/nouvel-adr.sh "Un titre" >/dev/null 2>&1
out=$(bash docs/adr/nouvel-adr.sh "Un titre" 2>&1); rc=$?
check "doublon : refusé" "$rc" "1"
check "doublon : aucun second fichier" "$(find docs/adr -name "*un-titre.md" | wc -l | tr -d ' ')" "1"

# Deux écritures, donc un rollback : un ADR absent de l'index ne se voit pas,
# c'est pire qu'un ADR non créé.
rm -f docs/adr/README.md
out=$(bash docs/adr/nouvel-adr.sh "Sans index" 2>&1); rc=$?
check "index absent : refusé" "$rc" "1"
if [ -f docs/adr/0004-sans-index.md ]; then ko "ADR créé alors que l'index manquait"; else ok "index absent : aucun ADR orphelin"; fi

# ----------------------------------------------------------------------------
# Le README annonce un nombre de cas. C'était le seul chiffre du dépôt sans
# gardien, dans le seul artefact majeur sans test - et il a déjà été faux.
#
# La comparaison porte sur réussis + échoués + SAUTÉS : sans les sautés, le
# total varierait selon la machine (shellcheck absent, liens symboliques
# indisponibles) et le contrôle serait rouge une fois sur deux, donc désactivé
# dans la semaine.
# ----------------------------------------------------------------------------
# +1 : l'assertion ci-dessous n'est pas encore comptée, et le README doit
# annoncer le total final, celui que la ligne RÉSULTAT affichera.
TOTAL=$((PASS + FAIL + SKIP + 1))
README="$(dirname "$SCRIPT")/README.md"
if [ -f "$README" ]; then
  annonce=$(awk '/^# 3\. Suite de tests - [0-9]+ cas/ { print $7; exit }' "$README")
  if [ -z "$annonce" ]; then
    ko "README : la ligne « Suite de tests - N cas » est introuvable"
  elif [ "$annonce" = "$TOTAL" ]; then
    ok "README : annonce bien $TOTAL cas"
  else
    ko "README : annonce $annonce cas, la suite en exécute $TOTAL"
  fi
fi
TOTAL=$((PASS + FAIL + SKIP))

echo ""
echo "════════════════════════════════════════════════════════"
printf " RÉSULTAT : %d réussis, %d échoués, %d sautés (%d cas)\n" "$PASS" "$FAIL" "$SKIP" "$TOTAL"
echo "════════════════════════════════════════════════════════"
cd /; rm -rf "$BASE"
[ "$FAIL" -eq 0 ]
