# TASKS-TRANSFER.md — Tareas atómicas del motor de transferencias

> Deriva de `SPEC-TRANSFER.md` y `PLAN-TRANSFER.md`. Regla de oro: una tarea =
> un prompt = un PR pequeño. Tests primero (constitución §1).

## T1 · Tests de aceptación — cubre R1–R9

**Archivo:** `src/transfers/test/transfers.test.ts`

- [ ] Monto <= 0 → 400 `VALIDATION_ERROR` (R2)
- [ ] Transferencia válida entre monedas → 201, débito + crédito convertido (R3, R8)
- [ ] Saldo insuficiente → 422 `INSUFFICIENT_FUNDS`, saldo intacto (R6, R7)
- [ ] Tasa expirada (>60 s) → 409 `RATE_EXPIRED`, sin movimientos (R4)
- [x] Asientos contables de una transferencia completada suman cero (R9)

**Depende de:** —
**Terminada si:** los 5 tests existen y **fallan por la razón correcta** (aún no
hay implementación).

---

## T2 · Creación, tasa y liquidación base — cubre R1, R2, R3, R4, R8

**Archivo:** `src/transfers/` (routes, service, repository, schemas, types)

- [ ] Validar cuerpo con zod (billeteras, monto entero > 0, moneda ISO 4217)
- [ ] Crear transferencia (CREATED) y congelar tasa con `rateFrozenAt` (RATE_FROZEN)
- [ ] Verificar vigencia de 60 s; si expiró → EXPIRED + 409
- [ ] Liquidar débito + crédito convertido dentro de una transacción ACID
      (`withTransaction`)

**Depende de:** T1
**Terminada si:** los tests de R1, R2, R3, R4 y R8 (camino feliz + expiración)
en verde.

---

## T3 · Bloqueo de saldo y concurrencia — cubre R5, R6, R7

**Archivo:** `src/transfers/repository.ts`, `src/transfers/service.ts`

- [ ] Bloquear saldo de origen con `SELECT … FOR UPDATE` (bloqueo pesimista)
- [ ] Saldo insuficiente → estado REJECTED + 422 (R6)
- [x] Garantizar saldo nunca negativo, incluido saldo == monto exacto (R7)
- [ ] Test de concurrencia: 2 transferencias en paralelo sobre la misma
      billetera no dejan saldo negativo

**Depende de:** T2
**Terminada si:** los tests de R5, R6, R7 y el de concurrencia en verde.

---

## T4 · Partida doble y robustez — cubre R9 + aclaraciones

**Archivo:** `src/transfers/repository.ts` (asientos), `src/transfers/service.ts`

- [x] Generar asientos `LedgerEntry` (DEBIT/CREDIT) que sumen cero (R9)
- [x] Rollback total si el crédito falla tras el débito (atomicidad, R8)
- [ ] Liberar el saldo bloqueado al pasar a EXPIRED o REJECTED
- [ ] Actualizar SPEC/PLAN si al implementar surge una regla nueva

**Depende de:** T3
**Terminada si:** suite completa en verde y los asientos cuadran en cero.

---

## T5 · Idempotencia y redondeo — cubre R10 y la regla de redondeo de R8

**Archivo:** `billeteras-mcp/src/reglas.ts`, `billeteras-mcp/tests/reglas.test.ts`

- [x] Mismo identificador y mismos datos devuelve el resultado original sin mover dinero otra vez (R10)
- [x] Mismo identificador con datos distintos se rechaza (R10)
- [x] Redondear el monto convertido al entero más cercano: mayor que 0,5 sube; 0,5 o menor baja (R8)

**Depende de:** T4
**Terminada si:** los tests de R10 y de redondeo en verde.

---

## Matriz de trazabilidad

| Regla | Tareas      |
|-------|-------------|
| R1    | T1, T2      |
| R2    | T1, T2      |
| R3    | T1, T2      |
| R4    | T1, T2      |
| R5    | T1, T3      |
| R6    | T1, T3      |
| R7    | T1, T3      |
| R8    | T1, T2, T4, T5 |
| R9    | T1, T4      |
| R10   | T5          |

Ninguna regla queda huérfana.

## Fase Clarify

Cerrada. Las decisiones están en `SPEC-TRANSFER.md` (R10, sección 4 y sección 6).
