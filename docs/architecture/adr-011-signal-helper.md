# ADR-011: un servicio privilegiado que solo envía señales

- Estado: aceptado (decisión de Dilan, 2026-12-24)
- Ámbito: Hardware Center › Procesos y `cortetsu kill`

## Contexto

Las acciones sobre procesos de otros usuarios fallaban con «Sin permiso». Dilan
quiere pausar, interrumpir, terminar y forzar el cierre de cualquier proceso,
también de root, sin contraseña ni confirmación, y poder automatizarlo.

## Decisión

- Un binario propio, `cortetsu-signal-helper`, activado por un socket de
  systemd. Acepta un UID fijado al instalar y cinco señales a un PID con su hora
  de inicio.
- El servicio corre con el UID de Dilan y una sola capacidad, `CAP_KILL`, que
  le da systemd. Basta para señalar a root y no hay ningún proceso con UID 0:
  aunque el servicio tuviera un fallo, no podría escribir archivos de root.
- Los procesos propios se señalan sin pasar por él.
- No hay lista de procesos protegidos ni confirmaciones. Todo queda en el
  journal. La única petición que se rechaza es `INT` al PID 1, porque systemd
  reinicia el equipo al recibirla (decisión de Dilan, 2026-12-24).
- Todo rollback lo retira siempre (`cortetsu`, `cortetsu-platform` y
  `cortetsu-rescue`), para que una vuelta atrás no deje nada
  con privilegios.

## Alternativas descartadas

- El mismo servicio con UID 0. Sin aislar podría escribir archivos de root, y
  aislarlo exige montajes privados que cuestan 30 ms en cada arranque: 68 ms de
  mediana con el servicio parado, frente a 31 ms así (objetivo: menos de 50).
- `pkexec` o `sudo` por señal: arrancan un proceso privilegiado cada vez, y sin
  una regla permanente piden contraseña.
- `CAP_KILL` en el binario de telemetría: daría el permiso a un programa mucho
  mayor, que lee entradas de muchas fuentes.
- Ampliar el actualizador del sistema: mezclaría dos permisos distintos.

## Consecuencias

- Cualquier programa que corra como Dilan puede terminar cualquier proceso del
  equipo. Es un riesgo aceptado: puede parar servicios o cerrar la sesión, pero
  el servicio no ejecuta código ni lee datos por nadie. Pausar un proceso de root sí puede facilitar
  explotar un fallo que ese proceso ya tuviera.
- El socket existe mientras está instalado; el proceso con `CAP_KILL`, solo
  mientras se usa y 30 segundos más.
