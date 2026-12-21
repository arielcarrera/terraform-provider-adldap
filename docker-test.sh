#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DOCKER="${DOCKER:-docker}"
TERRAFORM_IMAGE="${TERRAFORM_IMAGE:-hashicorp/terraform:1.9}"
DOCKER_USER="${DOCKER_USER:-$(id -u):$(id -g)}"
BUILD_DIR="${BUILD_DIR:-dist}"
PROVIDER_BINARY="${PROVIDER_BINARY:-terraform-provider-adldap}"
PROVIDER_VERSION="${PROVIDER_VERSION:-0.1.0}"
GOARCH="${GOARCH:-amd64}"
OUTPUT_PATH="${SCRIPT_DIR}/${BUILD_DIR}/${PROVIDER_BINARY}"

echo "[docker-test] Repositorio: ${SCRIPT_DIR}"
echo "[docker-test] Provider compilado esperado: ${OUTPUT_PATH}"

if [[ ! -f "${OUTPUT_PATH}" || ! -s "${OUTPUT_PATH}" ]]; then
  echo "[docker-test] ERROR: no se encontró un provider compilado en ${OUTPUT_PATH}." >&2
  echo "[docker-test] Ejecuta primero: ${SCRIPT_DIR}/docker-build.sh" >&2
  exit 1
fi

if [[ ! -x "${OUTPUT_PATH}" ]]; then
  echo "[docker-test] ERROR: el provider existe pero no es ejecutable: ${OUTPUT_PATH}" >&2
  echo "[docker-test] Ejecuta: chmod +x ${OUTPUT_PATH}" >&2
  exit 1
fi

echo "[docker-test] Provider encontrado:"
ls -lh "${OUTPUT_PATH}"

exec "${DOCKER}" run --rm -i \
  --user "${DOCKER_USER}" \
  --entrypoint sh \
  -e "BUILD_DIR=${BUILD_DIR}" \
  -e "PROVIDER_BINARY=${PROVIDER_BINARY}" \
  -e "PROVIDER_VERSION=${PROVIDER_VERSION}" \
  -e "GOARCH=${GOARCH}" \
  -v "${SCRIPT_DIR}:/workspace" \
  -w /workspace \
  "${TERRAFORM_IMAGE}" \
  -s <<'CONTAINER_SCRIPT'
set -eu

provider_dir="/tmp/provider-mirror/registry.terraform.io/lucidsoftware/adldap/${PROVIDER_VERSION}/linux_${GOARCH}"
mkdir -p "${provider_dir}"
cp "/workspace/${BUILD_DIR}/${PROVIDER_BINARY}" "${provider_dir}/${PROVIDER_BINARY}_v${PROVIDER_VERSION}"
chmod +x "${provider_dir}/${PROVIDER_BINARY}_v${PROVIDER_VERSION}"

printf "%s\n" \
  "provider_installation {" \
  "  filesystem_mirror {" \
  "    path = \"/tmp/provider-mirror\"" \
  "  }" \
  "}" > /tmp/terraform.rc
export TF_CLI_CONFIG_FILE=/tmp/terraform.rc

test_index=0
for example_file in $(find /workspace/examples -name "*.tf" | sort); do
  test_dir="/tmp/terraform-tests/test-${test_index}"
  test_index=$((test_index + 1))
  mkdir -p "${test_dir}"
  cp "${example_file}" "${test_dir}/example.tf"

  printf "%s\n" \
    "terraform {" \
    "  required_providers {" \
    "    ldap = {" \
    "      source  = \"lucidsoftware/adldap\"" \
    "      version = \"${PROVIDER_VERSION}\"" \
    "    }" \
    "  }" \
    "}" > "${test_dir}/versions.tf"

  terraform -chdir="${test_dir}" init -backend=false -input=false
  terraform -chdir="${test_dir}" validate
  echo "validated: ${example_file}"
done
CONTAINER_SCRIPT
