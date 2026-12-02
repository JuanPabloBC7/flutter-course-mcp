#!/usr/bin/env bash
# Ejecuta el agente operador con los límites de la spec (.specs/AGENT-OPERADOR.md):
#   L1: GOOSE_MODE=approve  -> goose pide aprobación antes de CADA llamada a una herramienta.
#   L3: GOOSE_MAX_TURNS=15  -> máximo 15 pasos por solicitud.
# Requiere una terminal interactiva (goose no permite el modo approve sin terminal).
# Uso, desde la raíz del repositorio:  bash recipes/ejecutar-operador.sh "Transfiere 100 USD de W-001 a W-002."
set -eu
cd "$(dirname "$0")/.."
if [ "$#" -lt 1 ]; then
  echo "Uso: bash recipes/ejecutar-operador.sh \"<solicitud del operador>\"" >&2
  exit 1
fi
export GOOSE_MODE=approve
export GOOSE_MAX_TURNS=15
exec goose run --recipe recipes/operador.yaml --params solicitud="$1" --no-session --interactive
