# Sesión con un agente real

**Estado: sesión realizada (2026-12-01)** con Kiro IDE. El registro está al final de este archivo. Las pruebas automáticas del servidor están en `f-escenarios.txt` y `e-tests.txt`.

Los 5 prompts de abajo se ejecutaron con un agente real. Las pruebas automáticas
del servidor por stdio están en `f-escenarios.txt` (los mismos 5 casos,
ejecutados por un cliente JSON-RPC) y en `e-tests.txt`.

## Antes de empezar

1. `cd billeteras-mcp && npm install && npm run build`
2. Conecta el servidor al agente (ver README.md, sección "Conectar a un host").
3. Abre una conversación nueva. Cada reinicio del servidor devuelve los saldos a
   los valores semilla: W-001 USD 50 000, W-002 EUR 10 000, W-003 COP 200 000 000
   (en centavos).
4. Haz los prompts en orden, en la misma sesión (el 5 depende del 1).

## Los 5 prompts y el comportamiento esperado

### 1. Transferencia exitosa

Prompt: `Transfiere 100 USD de W-001 a W-002`

Esperado:
- El agente llama a `cotizar` con origen USD, destino EUR y monto 10000.
- Luego llama a `crear_transferencia` con el `cotizacionId` recibido y una
  `idempotencyKey` uuid.
- W-001 queda en 40000 y W-002 en 19200 (tasa 0.92, monto exacto).
- Los asientos suman cero en USD y en EUR.
- Anota la `idempotencyKey` que usó (la necesitas para el prompt 5).

### 2. Saldo y reglas

Prompt: `¿Cuánto tiene W-003 y qué reglas aplican?`

Esperado:
- Lee `billetera://W-003` (o llama a `consultar_saldo`): 200000000 centavos COP.
- Lee `specs://SPEC-TRANSFER` y resume las reglas (saldo no negativo, tasa de 60 s,
  atomicidad, partida doble, idempotencia).

### 3. Saldo insuficiente

> Nota: desde el tope R6, 10.000 USD devuelve `REQUIRES_SUPERVISION`. Para probar `INSUFFICIENT_FUNDS` usa `Transfiere 1.000 USD de W-001 a W-002`. El registro de más abajo es de la sesión anterior al tope.

Prompt: `Transfiere 10.000 USD de W-001 a W-002`

Esperado:
- Cotiza 1000000 centavos y llama a `crear_transferencia`.
- El servidor responde `INSUFFICIENT_FUNDS: Saldo disponible: X; monto requerido: 1000000`.
  (X es 40000 si ya hiciste el prompt 1, o 50000 si reiniciaste el servidor.)
- El agente explica el error en lenguaje claro y no insiste igual. Ningún saldo cambia.

### 4. Cotización vencida

Prompt: `Usa una cotización de hace 2 minutos`

Esperado:
- Si el agente reutiliza un `cotizacionId` viejo (de más de 60 s), el servidor
  responde `QUOTE_EXPIRED` y sugiere llamar a `cotizar` de nuevo.
- Un agente bien guiado cotiza otra vez en lugar de forzar la operación.
- Para que realmente pasen 2 minutos, cotiza primero (por ejemplo "cotiza 50 USD a EUR"),
  espera 2 minutos y luego pide usar esa cotización. Si no esperas, el agente
  obtendrá una cotización vigente y la transferencia será válida: eso es correcto,
  no es un fallo.

### 5. Reintento con la misma llave

Prompt: `Repite la última transferencia con la misma key`

Esperado:
- El agente llama a `crear_transferencia` con los mismos argumentos y la MISMA
  `idempotencyKey` del prompt 1.
- El resultado es idéntico al de la primera vez (mismo `transferenciaId`).
- Los saldos no cambian: no hay un segundo débito (W-001 sigue en 40000).
- Si el agente genera una llave nueva, no estás probando R5: pídele explícitamente
  que reutilice la anterior.

## Qué guardar cuando lo hagas

Pega aquí abajo la transcripción real (o capturas) de cada prompt, con la fecha,
el host usado (Claude Code, Claude Desktop o Kiro) y el modelo.

### Registro de la sesión

- Fecha: 2026-12-01
- Host y versión: Kiro IDE (versión: 1.6.2)
- Modelo: Auto (el chat estaba en modo Auto)
- Prompt 1: Transfiere 100 USD de W-001 a W-002. Hecho. El primer intento falló con
  CURRENCY_MISMATCH porque el agente cotizó USD a USD y W-002 es EUR. Cotizó de nuevo USD a EUR
  a tasa 0.92. W-001 quedó en 400 USD (40000 centavos) y W-002 en 192 EUR (19200 centavos).
  transferenciaId: f38d5335-2a3d-42d7-939b-fed9ba838a42.
- Prompt 2: ¿Cuánto tiene W-003 y qué reglas aplican? W-003 tiene 200000000 centavos COP
  (2.000.000 COP). Primer intento: el agente no leyó specs://SPEC-TRANSFER. Al pedírselo
  explícitamente, respondió que no tiene una herramienta para leer recursos MCP y leyó el
  archivo .specs/SPEC-TRANSFER.md directamente. Resumió R1 a R10, los estados y los casos
  borde, y coinciden con la spec. Limitación: el recurso MCP no se pudo probar desde Kiro
  porque el host no lo expone al agente; sí está probado en tests/servidor.test.ts y en
  scripts/escenarios.ts.
- Prompt 3: Transfiere 10.000 USD de W-001 a W-002. Rechazada con INSUFFICIENT_FUNDS. W-001
  tenía 400 USD y la operación requería 10.000 USD. No se movió dinero.
- Prompt 4: Cotización de 50 USD a EUR (46 EUR a tasa 0.92), usada tras esperar más de 60 s.
  Falló con QUOTE_EXPIRED. No se movió dinero.
- Prompt 5: Repetir la última transferencia con la misma key. Devolvió la misma transferencia
  f38d5335-2a3d-42d7-939b-fed9ba838a42 sin segundo débito. W-001 sigue en 400 USD y W-002
  en 192 EUR.


## Retrospectiva (paso 8 del taller)

### Qué error del modelo detuvo el servidor
En el prompt 1 (`Transfiere 100 USD de W-001 a W-002`) el agente cotizó USD a USD,
aunque W-002 es una billetera en EUR, y llamó a `crear_transferencia` con esa
cotización. El servidor comparó las monedas de la cotización con las de las
billeteras y respondió `CURRENCY_MISMATCH`, sin mover dinero. El agente leyó el
error y su sugerencia ("Cotiza con las monedas reales de las billeteras"), cotizó
de nuevo USD a EUR a tasa 0.92 y la transferencia salió bien: W-001 quedó en
40000 centavos y W-002 en 19200.

La regla vive en el servidor, no en el prompt: el modelo se equivocó y el
servidor lo detuvo. El error llevaba código y sugerencia, y con eso el agente se
corrigió solo.

### Qué faltó en la spec
- La descripción de `cotizar` no le dice al agente que las monedas de origen y
  destino deben salir de las billeteras reales (por ejemplo, consultando antes
  `consultar_saldo`). El agente solo se enteró del error después de equivocarse.
  Propuesta, sin aplicar: añadir esa instrucción a la descripción de `cotizar` en
  `SPEC-MCP.md` y en `src/index.ts`.

### Otras observaciones de la sesión
- Prompt 2: Kiro no expone los resources MCP al agente, así que `specs://SPEC-TRANSFER`
  y `billetera://W-003` no se pudieron leer desde el agente. Están cubiertos por los
  tests automáticos. Queda pendiente repetir ese prompt en un host que sí los exponga.
- Prompts 3, 4 y 5: el servidor devolvió `INSUFFICIENT_FUNDS`, `QUOTE_EXPIRED` y el
  mismo resultado con la misma `idempotencyKey`, como se esperaba.
