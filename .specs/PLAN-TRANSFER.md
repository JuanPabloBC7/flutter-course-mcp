# PLAN-TRANSFER.md — Diseño técnico del motor de transferencias

> El *cómo*. Implementa las reglas R1–R10 de `SPEC-TRANSFER.md` respetando
> `CONSTITUTION.md`. Aquí sí se decide la tecnología.
>
> El motor se entrega como el servidor MCP `billeteras-mcp` (transporte stdio,
> estado en memoria). Las primitivas que expone están en `SPEC-MCP.md`. Para
> evitar confusiones: las reglas de este plan se citan como **SPEC-TRANSFER Rn**
> y las reglas R1–R5 de `SPEC-MCP.md`, que son las que usan el código y los
> tests, como **SPEC-MCP Rn**.

## 1. Diagrama de flujo

```
cotizar(origen, destino, monto)
      │
      v
¿monto entero > 0 y dentro del tope? ──no──> INVALID_AMOUNT        (SPEC-TRANSFER R2)
      │ si
      v
¿monto destino >= 1 tras redondear? ──no──> INVALID_AMOUNT
      │ si
      v
Congelar tasa y guardar cotización (TTL 60 s)                      (SPEC-TRANSFER R3, R4)
      │
      v
devuelve cotizacionId, tasa, montoDestino, expiraEn


crear_transferencia(origenId, destinoId, cotizacionId, idempotencyKey)
      │
      v
¿idempotencyKey ya procesada? ──si, mismos datos──> mismo resultado, sin mover dinero  (R10)
      │ no                  └─si, datos distintos─> IDEMPOTENCY_KEY_REUSED
      v
¿billeteras existen y son distintas? ──no──> WALLET_NOT_FOUND / SAME_WALLET
      │ si
      v
¿cotización existe y tiene < 60 s? ──no──> QUOTE_EXPIRED           (estado EXPIRADA, R4)
      │ si
      v
¿monedas de las billeteras = monedas de la cotización? ──no──> CURRENCY_MISMATCH
      │ si
      v
¿monto equivale a <= 5 000 USD? ──no──> REQUIRES_SUPERVISION       (SPEC-MCP R6, E1)
      │ si
      v
¿saldo origen >= monto? ──no──> INSUFFICIENT_FUNDS                 (estado RECHAZADA, R6, R7)
      │ si
      v
Operación atómica en memoria:                                      (R8)
  - debitar origen
  - acreditar destino (monto convertido)
  - generar asientos que suman cero por moneda                     (R9)
      │        │
      │   fallo al acreditar ──> restaurar ambos saldos, TRANSFER_FAILED
      v
guardar resultado por idempotencyKey, consumir la cotización
      │
      v
estado COMPLETADA: devuelve la transferencia con sus asientos
```

Los estados EXPIRADA y RECHAZADA de la SPEC no se guardan como transferencias:
el servidor responde el error correspondiente, no mueve dinero y no genera
asientos (ver sección 4).

## 2. Contrato de las primitivas MCP

El contrato completo (descripciones para el modelo, anotaciones) está en
`SPEC-MCP.md` sección 2. Aquí se fijan las entradas y salidas.

### `consultar_saldo` (solo lectura)

- Entrada: `billeteraId` (string).
- Salida: `{ billeteraId, moneda, saldo }`. El saldo es un entero en unidades
  mínimas.

### `cotizar` (solo lectura)

- Entrada: `origen` y `destino` (enum `USD`, `EUR`, `COP`) y `monto` (entero
  positivo en unidades mínimas de la moneda de origen).
- Salida (`structuredContent`): `{ cotizacionId, tasa, montoDestino, expiraEn }`.
  `montoDestino` es un entero; `expiraEn` es una fecha ISO 8601.

### `crear_transferencia` (escritura, idempotente)

- Entrada: `origenId`, `destinoId`, `cotizacionId` y `idempotencyKey` (uuid).
- Salida: `{ transferenciaId, origenId, destinoId, monedaOrigen, monedaDestino,
  montoOrigen, montoDestino, tasa, asientos, saldoOrigen, saldoDestino }`.
  Cada asiento es `{ cuenta, moneda, direccion, monto }`.

### Resources y prompt

- `specs://SPEC-TRANSFER` (`text/markdown`): devuelve `.specs/SPEC-TRANSFER.md`.
- `billetera://{id}` (`application/json`): `{ id, moneda, saldo }`. Un id
  inexistente es un error estándar del protocolo (recurso no encontrado).
- Prompt `auditar_transferencia` (argumento `transferenciaId`): guía para revisar
  una transferencia contra las invariantes.

## 3. Tipos principales

Definidos en `billeteras-mcp/src/reglas.ts`. No usan `float` para dinero.

```ts
type Currency = 'USD' | 'EUR' | 'COP';           // ISO 4217

interface Wallet { id: string; currency: Currency; balance: number }  // centavos

interface JournalEntry {
  account: string;                                // billetera o FX_CLEARING_<moneda>
  currency: Currency;
  direction: 'DEBIT' | 'CREDIT';
  amount: number;                                 // entero, unidad mínima
}

// Tasas: enteros escalados a millonésimas (1_000_000 = 1.0), tipo bigint.
type RateTable = Record<Currency, Record<Currency, bigint>>;
```

Las tasas viven en una tabla interna fija (`billeteras-mcp/src/datos.ts`), junto
con las tres billeteras semilla: W-001 (USD 50 000), W-002 (EUR 10 000) y W-003
(COP 200 000 000), en unidades mínimas.

## 4. Errores

Todos los errores de negocio se devuelven como resultado con `isError: true` y
el texto `CODIGO: mensaje. Sugerencia`. El servidor no lanza excepciones por
reglas de negocio. La tabla completa con las sugerencias está en `SPEC-MCP.md`
sección 4.

| Código | Cuándo | Estado de la SPEC |
|--------|--------|-------------------|
| `INVALID_AMOUNT` | Monto no entero, ≤ 0, sobre el tope o que daría 0 al convertir | Validación (SPEC-TRANSFER R2) |
| `WALLET_NOT_FOUND` | Alguna billetera no existe | — |
| `SAME_WALLET` | Origen y destino son la misma billetera | — |
| `QUOTE_EXPIRED` | La cotización no existe, ya se usó o tiene 60 s o más | EXPIRADA (R4) |
| `REQUIRES_SUPERVISION` | El monto equivale a más de 5 000 USD | SPEC-MCP R6 (E1 del agente) |
| `QUOTE_UNAVAILABLE` | Caída simulada de `cotizar` (solo pruebas) | E2 del agente |
| `CURRENCY_MISMATCH` | La moneda de una billetera no coincide con la cotización | — |
| `INSUFFICIENT_FUNDS` | Saldo de origen menor que el monto | RECHAZADA (R6, R7) |
| `IDEMPOTENCY_KEY_REUSED` | Misma llave con datos distintos | R10 |
| `TRANSFER_FAILED` | Falló el crédito y el débito se revirtió | Atomicidad (R8) |

En todos estos errores no cambia ningún saldo y no se genera ningún asiento.

## 5. Decisiones técnicas

### Almacenamiento y atomicidad (SPEC-TRANSFER R7, R8, R9)

- **Estado en memoria** (`Map` de billeteras, cotizaciones y transferencias por
  `idempotencyKey`). Se reinicia con el proceso; no hay base de datos.
  *Alternativa descartada:* PostgreSQL con transacción ACID. Está fuera del
  alcance del servidor (`SPEC-MCP.md` §6, no-objetivos) y agregaría
  dependencias que la constitución prohíbe sin aprobación.
- **Atomicidad por restauración:** el débito y el crédito se aplican juntos. Si
  el crédito falla, se restauran los dos saldos a su valor anterior y no se
  registran asientos (SPEC-MCP R3). El paso de crédito es inyectable para poder
  simular el fallo en los tests.
- **Asientos por moneda:** cada transferencia genera cuatro asientos con cuentas
  puente `FX_CLEARING_<moneda>`, de modo que la suma de débitos menos créditos
  es cero en cada moneda por separado (SPEC-MCP R4). Si los asientos no suman
  cero, la operación no se aplica.

### Concurrencia (SPEC-TRANSFER R5, R7)

- Validar, debitar y acreditar ocurren en una sola operación **síncrona**, sin
  puntos de intercalado (Node ejecuta el código en un solo hilo). Dos solicitudes
  no pueden leer el mismo saldo a la vez, así que el saldo no puede quedar
  negativo.
- El bloqueo de saldo (SPEC-TRANSFER R5) no se modela como un estado visible
  (`SPEC-MCP.md` §6). Como no existe un bloqueo persistente, "liberar el saldo
  bloqueado" en EXPIRADA y RECHAZADA se cumple porque el saldo nunca se toca
  antes de validar.
- *Alternativa descartada:* bloqueo pesimista (`SELECT … FOR UPDATE`). Solo tiene
  sentido con una base de datos compartida.

### Congelado de tasa (SPEC-TRANSFER R3, R4)

- `cotizar` guarda la tasa y la marca de tiempo; `crear_transferencia` la acepta
  solo si tiene menos de 60 s. El reloj se inyecta (`now`): las reglas nunca
  leen la hora por su cuenta.
- La cotización es de un solo uso: al completarse la transferencia se consume.
- Solo para pruebas, la variable `BILLETERAS_QUOTE_TTL_MS` permite acortar la
  vigencia (nunca superar 60 s). En producción no se define.
- Solo para pruebas, la variable `BILLETERAS_QUOTE_FAILURES` hace que las primeras
  N llamadas a `cotizar` fallen con `QUOTE_UNAVAILABLE`. Sirve para probar el
  escalamiento E2 del agente. En producción no se define.

### Representación del dinero (constitución §4, §5)

- Todo monto es un entero en la unidad mínima de la moneda. Monedas ISO 4217.
- Las tasas son `bigint` escalados a millonésimas. El monto destino se calcula
  con aritmética entera exacta: `monto × tasa ÷ 1 000 000`.
- **Redondeo:** al entero más cercano. Si el resto es mayor que la mitad del
  divisor, sube al entero siguiente; si es la mitad o menos, baja (ver
  sección 7). Nunca se usan flotantes; el único número decimal es `tasa` en la
  salida, solo para mostrarse.
- Si el monto destino redondeado es menor que 1, `cotizar` responde
  `INVALID_AMOUNT`.

### Ubicación del código

- `billeteras-mcp/src/reglas.ts`: reglas puras (no conocen MCP, stdio ni zod).
- `billeteras-mcp/src/datos.ts`: billeteras semilla y tabla de tasas.
- `billeteras-mcp/src/index.ts`: servidor MCP; solo traduce entre MCP y las
  reglas. Los logs van por `console.error`, nunca `console.log` (stdout es el
  canal del protocolo).
- `billeteras-mcp/tests/`: tests de reglas, de servidor y de escenarios.

### Dependencias

- Usa las ya declaradas en `billeteras-mcp/package.json`:
  `@modelcontextprotocol/server` 2.4.0 y `zod` 4.6.7; de desarrollo
  `typescript` 7.0.2, `tsx` 4.23.15 y `@types/node` 20.19.43. **No** se agregan
  dependencias nuevas (constitución, stack permitido).

## 6. Estrategia de pruebas

- Runner nativo de Node (`node:test`) sin framework adicional. Comandos desde
  `billeteras-mcp/`: `npm test`, `npm run typecheck` y `npm run escenarios`.
- `tests/reglas.test.ts`: reglas puras con reloj inyectado. Un test por cada
  regla SPEC-MCP R1–R5 más validaciones (misma billetera, billetera inexistente,
  moneda distinta, monto inválido).
- `tests/servidor.test.ts` y `tests/escenarios.test.ts`: levantan el servidor real
  por stdio y verifican las primitivas y los 6 escenarios de aceptación.
- R10 (idempotencia): un test para el reintento con el mismo identificador y otro
  para el mismo identificador con datos distintos.
- No se requiere un test de concurrencia con base de datos: la operación es
  síncrona (ver "Concurrencia").
- Tests primero: ninguna tarea se implementa sin un test que falle antes
  (constitución).

## 7. Decisiones de reglas resueltas (Clarify cerrado)

Estas decisiones de la SPEC ya están confirmadas:

- Idempotencia (R10): se exige un identificador por intento. Mismo identificador
  y mismos datos devuelve el resultado original; no vence mientras el servicio
  esté en ejecución.
- Saldo bloqueado en EXPIRADA/RECHAZADA: se libera completo.
- Misma moneda entre billeteras distintas: permitida con tasa 1:1.
- Fuente de la tasa: tablas internas. Monto convertido: entero redondeado al
  más cercano (mayor que 0,5 sube; 0,5 o menor baja).
- Asientos contables: solo COMPLETADA genera asientos; RECHAZADA y EXPIRADA no.

## 8. Trazabilidad SPEC-TRANSFER → implementación

| Regla (SPEC-TRANSFER) | Dónde se implementa | Código de error / resultado |
|-----------------------|---------------------|-----------------------------|
| R1 solicitud con origen, destino y monto | Entradas de `cotizar` y `crear_transferencia` (zod) | Error de validación del SDK |
| R2 monto > 0 | `quote` en `reglas.ts` | `INVALID_AMOUNT` |
| R3 congelar tasa | `cotizar` | `cotizacionId`, `tasa` |
| R4 vigencia de 60 s | `transfer` en `reglas.ts` | `QUOTE_EXPIRED` |
| R5 bloquear saldo | Operación síncrona (sin estado visible) | — |
| R6 saldo insuficiente | `transfer` en `reglas.ts` | `INSUFFICIENT_FUNDS` |
| R7 saldo nunca negativo | `transfer` en `reglas.ts` | `INSUFFICIENT_FUNDS` |
| R8 débito y crédito atómicos | `transfer` en `reglas.ts` (restauración) | `TRANSFER_FAILED` |
| R9 asientos que suman cero | `transfer` en `reglas.ts` (cuentas `FX_CLEARING`) | `asientos` en la salida |
| R10 idempotencia | `transfer` en `reglas.ts` (`idempotencyKey`) | Mismo resultado / `IDEMPOTENCY_KEY_REUSED` |
