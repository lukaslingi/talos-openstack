#!/usr/bin/env bash
# Einstiegspunkt für Woodpecker (und lokal): führt ein Playbook für eine Umgebung aus.
#
#   ci/run.sh <playbook> [weitere ansible-playbook-Argumente]
#   TF_ENV=staging ci/run.sh infra -e tf_action=plan
#
# Vault-Passwort: aus $ANSIBLE_VAULT_PASSWORD (Woodpecker-Secret) oder einem bereits
# gesetzten $ANSIBLE_VAULT_PASSWORD_FILE.
set -euo pipefail

PLAYBOOK="${1:?Aufruf: $0 <playbook> [args]}"
shift
ENVIRONMENT="${TF_ENV:-prod}"

[[ "$PLAYBOOK" =~ ^[a-z0-9-]+$ ]]    || { echo "ungültiger Playbook-Name: $PLAYBOOK" >&2; exit 1; }
[[ "$ENVIRONMENT" =~ ^[a-z0-9-]+$ ]] || { echo "ungültige Umgebung: $ENVIRONMENT" >&2; exit 1; }

cd "$(dirname "$0")/../ansible"
[[ -d "inventories/${ENVIRONMENT}" ]] || { echo "inventories/${ENVIRONMENT} fehlt" >&2; exit 1; }

umask 077
if [[ -n "${ANSIBLE_VAULT_PASSWORD:-}" ]]; then
  VAULT_PASS_FILE="$(mktemp)"
  trap 'rm -f "$VAULT_PASS_FILE"' EXIT
  printf '%s' "$ANSIBLE_VAULT_PASSWORD" > "$VAULT_PASS_FILE"
  export ANSIBLE_VAULT_PASSWORD_FILE="$VAULT_PASS_FILE"
  unset ANSIBLE_VAULT_PASSWORD
fi

ansible-playbook -i "inventories/${ENVIRONMENT}" "playbooks/${PLAYBOOK}.yml" "$@"
