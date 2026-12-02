# TASKS-TRANSFER.md — Tareas atómicas del motor de transferencias

> Deriva de `SPEC-TRANSFER.md` y `PLAN-TRANSFER.md`. Regla de oro: una tarea =
> un prompt = un PR pequeño. Tests primero (constitución). Las reglas se citan
> como R1–R10 de `SPEC-TRANSFER.md`. Si al implementar surge una regla nueva, se
> actualizan primero la SPEC y el PLAN.
>
> Todo el código vive en `billeteras-mcp/`. Los comandos se ejecutan desde esa
> carpeta: `npm test`, `npm run typecheck` y `npm run escenarios`.

## T1 · Tests de aceptación — cubre R1–R10

**Archivos:** `tests/reglas.test.ts`, `tests/servidor.test.ts`, `tests/escenarios.test.ts`

- [x] Monto no entero o menor o igual a cero → `INVALID_AMOUNT`, sin cambiar saldos (R2)
- [x] Transferencia válida entre monedas → débito en origen y crédito convertido en destino (R3, R8)
- [x] Saldo insuficiente → `INSUFFICIENT_FUNDS`, saldos intactos (R6, R7)
- [x] Cotización de 60 s o más → `QUOTE_EXPIRED`, sin movimientos (R4)
- [x] Asientos de una transferencia completada suman cero en cada moneda (R9)
- [x] Reintento con la misma `idempotencyKey` → mismo resultado, un solo débito (R10)
- [x] Dos billeteras distintas de la misma moneda → tasa 1:1 (R3, R8)

**Depende de:** —
**Terminada si:** los tests existen y pasan con `npm test`. La evidencia de los
tests fallando antes de la implementación está en
`billeteras-mcp/evidencia/e0-tests-primero-fallando.txt`.

---

## T2 · Entradas, cotización y liquidación base — cubre R1, R2, R3, R4, R8

**Archivos:** `src/index.ts` (tools y zod), `src/reglas.ts` (`quote`, `transfer`)

- [x] Validar las entradas de las tools con zod (monedas ISO 4217, `idempotencyKey` uuid); un argumento con tipo equivocado se rechaza antes de las reglas (R1)
- [x] `cotizar` congela la tasa y devuelve `cotizacionId`, `tasa`, `montoDestino` y `expiraEn` sin mover dinero (R3)
- [x] Vigencia de 60 s con reloj inyectado; una cotización se consume al completar la transferencia (R4)
- [x] `crear_transferencia` debita el origen y acredita el monto convertido en el destino (R8)

**Depende de:** T1
**Terminada si:** los tests de R1, R2, R3, R4 y R8 (camino feliz y expiración) están en verde.

---

## T3 · Saldo y validaciones de billeteras — cubre R5, R6, R7

**Archivos:** `src/reglas.ts` (`transfer`)

- [x] Validar saldo, débito y crédito en una sola operación síncrona, sin puntos de intercalado (R5)
- [x] Saldo insuficiente → `INSUFFICIENT_FUNDS` con el mensaje "Saldo disponible: X; monto requerido: Y" (R6)
- [x] Saldo nunca negativo, incluido saldo igual al monto exacto (R7)
- [x] Billetera inexistente → `WALLET_NOT_FOUND`; mismo id → `SAME_WALLET`; moneda distinta a la cotización → `CURRENCY_MISMATCH`

**Depende de:** T2
**Terminada si:** los tests de R5, R6 y R7 y los de validaciones de billeteras están en verde.

---

## T4 · Partida doble y atomicidad — cubre R8, R9

**Archivos:** `src/reglas.ts` (`transfer`)

- [x] Generar asientos DEBIT/CREDIT con cuentas `FX_CLEARING_<moneda>` que sumen cero en cada moneda (R9)
- [x] Si el crédito falla tras el débito, restaurar ambos saldos y no registrar asientos (R8)
- [x] Tras un fallo se puede reintentar con la misma `idempotencyKey` y la misma cotización (R8, R10)

**Depende de:** T3
**Terminada si:** la suite completa está en verde y los asientos cuadran en cero.

---

## T5 · Idempotencia y redondeo — cubre R10 y la regla de redondeo de R8

**Archivos:** `src/reglas.ts`, `tests/reglas.test.ts`

- [x] Mismo identificador y mismos datos devuelve el resultado original sin mover dinero otra vez (R10)
- [x] Mismo identificador con datos distintos se rechaza con `IDEMPOTENCY_KEY_REUSED` (R10)
- [x] Redondear el monto convertido al entero más cercano: mayor que 0,5 sube; 0,5 o menos baja (R8)

**Depende de:** T4
**Terminada si:** los tests de R10 y de redondeo están en verde.

---

## T6 · Tope de supervisión — cubre SPEC-MCP R6 (E1 de `AGENT-OPERADOR.md`)

**Archivos:** `src/reglas.ts`, `tests/reglas.test.ts`, `scripts/escenarios.ts`

- [x] Más de 5 000 USD equivalentes → `REQUIRES_SUPERVISION`, sin mover dinero ni consumir la cotización
- [x] Monto igual a 5 000 USD se permite; la equivalencia usa la tabla interna de tasas (USD, EUR y COP)
- [x] La regla se evalúa antes que el saldo (R1)
- [x] Escenario 6 de aceptación contra el servidor real por stdio

**Depende de:** T5
**Terminada si:** los tests de R6 y el escenario 6 están en verde.

---

## T7 · Fallo simulado de `cotizar` (solo pruebas) — apoya E2 de `AGENT-OPERADOR.md`

**Archivos:** `src/reglas.ts`, `src/index.ts`, `tests/reglas.test.ts`, `tests/servidor.test.ts`

- [x] Con `BILLETERAS_QUOTE_FAILURES=N`, las primeras N llamadas a `cotizar` responden `QUOTE_UNAVAILABLE` sin mover dinero y después funciona
- [x] Sin la variable, `cotizar` nunca falla por esta vía; un valor inválido se rechaza
- [x] Prueba contra el servidor real por stdio con la variable de entorno

**Depende de:** T6
**Terminada si:** los tests del fallo simulado están en verde.

---

## Matriz de trazabilidad

| Regla | Tareas          |
|-------|-----------------|
| R1    | T1, T2          |
| R2    | T1, T2          |
| R3    | T1, T2          |
| R4    | T1, T2          |
| R5    | T3              |
| R6    | T1, T3          |
| R7    | T1, T3          |
| R8    | T1, T2, T4, T5  |
| R9    | T1, T4          |
| R10   | T1, T5          |

Ninguna regla queda huérfana. El tope de supervisión (SPEC-MCP R6) se cubre en T6.

## Fase Clarify

Cerrada. Las decisiones están en `SPEC-TRANSFER.md` (R10, sección 4 y sección 6).
