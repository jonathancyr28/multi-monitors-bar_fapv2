#!/bin/bash
# Synchronise le fork avec l'upstream (FrederykAbryan/multi-monitors-bar_fapv2)
# et ré-intègre les mises à jour dans la branche de correctifs.
#
# Usage : ./sync-upstream.sh
# Après un merge réussi, déployer avec ./reinstall.sh
set -euo pipefail

BRANCH="fixes/code-review-2026-07"
cd "$(dirname "${BASH_SOURCE[0]}")"

if ! git diff-index --quiet HEAD --; then
    echo "❌ Modifications locales non commitées — commit ou stash d'abord."
    exit 1
fi

echo "==> Récupération de l'upstream…"
git fetch upstream

echo "==> Mise à jour de main (miroir de l'upstream)…"
git checkout main
if ! git merge --ff-only upstream/main; then
    echo "❌ main a divergé de upstream/main — ne commitez jamais sur main, uniquement sur $BRANCH."
    exit 1
fi
git push origin main

echo "==> Intégration dans $BRANCH…"
git checkout "$BRANCH"
if git merge --no-edit upstream/main; then
    git push origin "$BRANCH"
    echo ""
    echo "✅ Fork synchronisé. Nouveautés upstream intégrées dans $BRANCH."
    echo "   Vérifier FIX-TO-DO.md : l'upstream a peut-être corrigé des entrées du registre."
    echo "   Déployer avec : ./reinstall.sh"
else
    echo ""
    echo "⚠️  CONFLITS de merge — l'upstream a modifié du code que nos correctifs touchent."
    echo "   Fichiers en conflit :"
    git diff --name-only --diff-filter=U | sed 's/^/     - /'
    echo "   Résoudre, puis : git add -A && git commit && git push origin $BRANCH"
    echo "   Pour abandonner : git merge --abort"
fi
