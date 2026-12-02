# recipes

Recetas de goose del agente operador. Spec: `.specs/AGENT-OPERADOR.md`.

| Archivo | Qué es |
| --- | --- |
| `operador.yaml` | Agente principal: instrucciones, extensión `billeteras` (3 tools) y subreceta `auditor` |
| `auditor.yaml` | Subreceta de solo lectura: audita el resultado de una transferencia. No tiene herramientas |
| `ejecutar-operador.sh` | Ejecuta el agente con `GOOSE_MODE=approve` (L1) y `GOOSE_MAX_TURNS=15` (L3) |

## Requisitos

- Ollama corriendo con el modelo `qwen2.5:3b` (`OLLAMA_CONTEXT_LENGTH=8192 ollama serve`).
- goose CLI configurado con el proveedor Ollama.
- Servidor compilado: `cd billeteras-mcp && npm run build`.

## Ejecutar (desde la raíz del repositorio)

```bash
bash recipes/ejecutar-operador.sh "¿Cuánto tiene W-003?"
```

En modo `approve` goose pregunta **Allow / Always Allow / Deny / Cancel** antes de cada
herramienta. Para respetar L1, usa **Allow** o **Deny**; evita **Always Allow**, que
guarda un permiso permanente.

## Variables solo para pruebas del servidor

- `BILLETERAS_QUOTE_FAILURES=2`: las dos primeras cotizaciones fallan (caso 6 de los evals).
- `BILLETERAS_QUOTE_TTL_MS`: acorta la vigencia de las cotizaciones.

Pasan al servidor a través de goose. Ejemplo:
`BILLETERAS_QUOTE_FAILURES=2 bash recipes/ejecutar-operador.sh "Transfiere 100 USD de W-001 a W-002."`
