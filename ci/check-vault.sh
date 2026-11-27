#!/usr/bin/env bash
# Bricht ab, wenn eine Vault-Datei unverschlüsselt im Repo liegt.
# Auch als Git-Hook nutzbar:  ln -s ../../ci/check-vault.sh .git/hooks/pre-commit
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")/.."

status=0
for f in ansible/inventories/*/group_vars/all/vault.yml \
         ansible/inventories/*/group_vars/all/cluster_secrets.yml; do
  [[ -e "$f" ]] || continue
  if ! head -n1 "$f" | grep -q '^\$ANSIBLE_VAULT;'; then
    echo "FEHLER: $f ist nicht mit ansible-vault verschlüsselt" >&2
    status=1
  fi
done
exit "$status"
