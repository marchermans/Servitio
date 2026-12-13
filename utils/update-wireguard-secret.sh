#!/bin/bash

# Seal a secret value into the hermans-code-usenet chart's SealedSecret template,
# following the same pattern as update-webdav-secret.sh: build a plain Secret
# manifest client-side and pipe it through `kubeseal --format yaml`.
#
# Usage:
#   printf '%s' '<secret-value>' | ./update-wireguard-secret.sh [secret-name] [key-name]
#
# Defaults: secret 'protonvpn-wireguard-key', key 'wireguard_private_key'.
# The value is read from stdin (trailing newlines are stripped).

set -o pipefail

SECRET_NAME="${1:-protonvpn-wireguard-key}"
KEY_NAME="${2:-wireguard_private_key}"

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" >/dev/null 2>&1 && pwd )"
PROJECT_DIR=$(realpath "${SCRIPT_DIR}/../")

SERVICE_NAME="hermans-code-usenet"
APPLICATION_FILE="${PROJECT_DIR}/hermans-code-services/templates/${SERVICE_NAME}.yaml"
SECRET_FILE="${PROJECT_DIR}/hermans-code-charts/${SERVICE_NAME}/templates/sealed-secret.yaml"

# Namespace comes from the ArgoCD Application template, same as update-webdav-secret.sh.
SERVICE_NAMESPACE=$(yq eval '.spec.destination.namespace' "${APPLICATION_FILE}")
if [ -z "${SERVICE_NAMESPACE}" ] || [ "${SERVICE_NAMESPACE}" = "null" ]; then
    echo "Service namespace is not set in ${APPLICATION_FILE}." >&2
    exit 1
fi

secret_value=$(cat)
if [ -z "${secret_value}" ]; then
    echo "No secret value read from stdin." >&2
    exit 2
fi

# Client-side dry-run Secret -> kubeseal. No sync-wave annotation: the cluster's
# existing SealedSecrets carry none, and wave gating on a kind without health
# checks can block later waves; the Deployment retries until the Secret exists.
kubectl create secret generic "$SECRET_NAME" -n "$SERVICE_NAMESPACE" \
    --from-literal="$KEY_NAME=$secret_value" \
    --dry-run=client -o yaml | kubeseal --format yaml > "$SECRET_FILE"
seal_status=$?
if [ $seal_status -ne 0 ] || [ ! -s "$SECRET_FILE" ]; then
    echo "kubeseal failed; $SECRET_FILE not written." >&2
    rm -f "$SECRET_FILE"
    exit 3
fi

echo "Sealed secret written to $SECRET_FILE"