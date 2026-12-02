# AGENTS.md

## Proyecto
Servidor MCP `billeteras-mcp` (transferencias multidivisa USD, EUR y COP).
Este repositorio trabaja con Spec-Driven Development: las specs en `.specs/`
son la fuente de verdad, no el historial del chat.

## Lectura obligatoria antes de actuar
Lee en este orden y no empieces ninguna tarea sin haberlos leído:

1. `.specs/CONSTITUTION.md`: reglas globales que no se pueden violar.
2. `.specs/SPEC-TRANSFER.md`: qué hace el motor de transferencias y sus reglas.
3. `.specs/SPEC-MCP.md`: qué primitivas expone el servidor y las reglas R1 a R5.
4. `.specs/PLAN-TRANSFER.md`: decisiones técnicas y contratos.
5. `.specs/TASKS-TRANSFER.md`: tareas y su estado. Trabaja una tarea a la vez.
6. `.specs/AGENT-OPERADOR.md`: spec del agente operador (límites L1 a L3, escalamiento E1 y E2). Léela solo si trabajas en el agente.

## Comandos (desde `billeteras-mcp/`)
- Instalar: `npm install`
- Compilar: `npm run build`
- Tipos: `npm run typecheck`
- Tests: `npm test`
- Escenarios de aceptación: `npm run escenarios`

## Límites
- No modifiques `.specs/` sin aprobación humana.
- No edites los tests para hacerlos pasar; si un test está mal, el error está en la spec o en el plan.
- No agregues dependencias sin permiso explícito.
- Si cambias una regla, actualiza primero la spec y luego el código.
- Los logs del servidor van por `console.error`, nunca `console.log` (stdout es el canal del protocolo).
