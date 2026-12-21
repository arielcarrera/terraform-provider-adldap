#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DOCKER="${DOCKER:-docker}"
GO_IMAGE="${GO_IMAGE:-golang:1.27.5}"
DOCKER_USER="${DOCKER_USER:-$(id -u):$(id -g)}"
BUILD_DIR="${BUILD_DIR:-dist}"
PROVIDER_BINARY="${PROVIDER_BINARY:-terraform-provider-adldap}"
GOARCH="${GOARCH:-amd64}"
OUTPUT_PATH="${SCRIPT_DIR}/${BUILD_DIR}/${PROVIDER_BINARY}"
CONTAINER_OUTPUT_DIR="/workspace/${BUILD_DIR}"
CONTAINER_OUTPUT_PATH="${CONTAINER_OUTPUT_DIR}/${PROVIDER_BINARY}"

echo "[docker-build] Repositorio: ${SCRIPT_DIR}"
echo "[docker-build] Imagen Go: ${GO_IMAGE}"
echo "[docker-build] Salida: ${OUTPUT_PATH}"
echo "[docker-build] Montaje workspace: ${SCRIPT_DIR}:/workspace"
echo "[docker-build] Montaje dist: ${SCRIPT_DIR}/${BUILD_DIR}:${CONTAINER_OUTPUT_DIR}"

if ! command -v "${DOCKER}" >/dev/null 2>&1; then
  echo "[docker-build] ERROR: no se encontró el comando '${DOCKER}'." >&2
  exit 127
fi

if ! "${DOCKER}" info >/dev/null 2>&1; then
  echo "[docker-build] ERROR: Docker no está disponible o el daemon no está iniciado." >&2
  exit 1
fi

mkdir -p "${SCRIPT_DIR}/${BUILD_DIR}"

docker_command=(
  "${DOCKER}" run --rm
  --user "${DOCKER_USER}" \
  -e GOOS=linux \
  -e "GOARCH=${GOARCH}" \
  -e CGO_ENABLED=0 \
  -e GOCACHE=/tmp/gocache \
  -e GOMODCACHE=/tmp/gomodcache \
  -v "${SCRIPT_DIR}:/workspace" \
  -v "${SCRIPT_DIR}/${BUILD_DIR}:${CONTAINER_OUTPUT_DIR}" \
  -w /workspace \
  "${GO_IMAGE}" \
  sh -c "set -eux; \
    echo '[container] pwd:'; pwd; \
    echo '[container] go version:'; go version; \
    echo '[container] go environment:'; go env GOOS GOARCH CGO_ENABLED GOMODCACHE GOCACHE; \
    echo '[container] workspace:'; ls -ld /workspace; \
    echo '[container] dist mount:'; ls -ld ${CONTAINER_OUTPUT_DIR}; \
    go mod download; \
    go run github.com/hashicorp/terraform-plugin-docs/cmd/tfplugindocs generate --provider-name=ldap --rendered-provider-name=\"LDAP\"; \
    go build -x -v -trimpath -o ${CONTAINER_OUTPUT_PATH} .; \
    test -s ${CONTAINER_OUTPUT_PATH}; \
    echo '[container] generated output:'; ls -lh ${CONTAINER_OUTPUT_PATH}"
)

printf "[docker-build] Ejecutando:"
printf " %q" "${docker_command[@]}"
printf "\n"

"${docker_command[@]}"

if [[ ! -s "${OUTPUT_PATH}" ]]; then
  echo "[docker-build] ERROR: el build terminó sin generar ${OUTPUT_PATH}." >&2
  exit 1
fi

echo "[docker-build] Build completado: ${OUTPUT_PATH}"
ls -lh "${OUTPUT_PATH}"
