---
description: Investigar un bug con evidencia, test de reproducción y verificación
---

Cargá la skill [`debug`](../skills/debug/SKILL.md) y seguí su protocolo.

Pedido del operador:

$ARGUMENTS

Reglas de esta ejecución:

1. No edites código todavía. Primero hacé la **detección fehaciente**: backend
   real, comando real, logs, versión, adaptador, reproducción y primera
   discontinuidad. Si faltan datos, pedí una lista corta y concreta.
2. Informá la detección y el **plan** antes de tocar archivos. Si el cambio es
   grande o ambiguo, esperá aprobación.
3. Escribí primero un test que falle por la causa detectada; después corregí.
4. Usá subagentes: `explore` para relevar, `planner` para el plan,
   `implementer` para un paso por vez, `test-fixer` solo si hace falta y
   `verifier` al final.
5. Enviá un bloque `## PROGRESO` después de cada fase. No resumas todo al final.
6. No formatees todo el repo ni construyas `.deb` antes de cerrar la detección y
   el test.

Empezá por la fase 0/1 y devolvé `## DETECCIÓN` o las preguntas que falten.
