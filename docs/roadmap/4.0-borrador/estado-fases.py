#!/usr/bin/env python3
"""Añade o actualiza las columnas `estado_f0` y `estado_f3` de la matriz r1.

Idempotente: vuelve a calcular ambas columnas desde las tablas de este archivo
y conserva intactas las 26 columnas de r1. Ejecutar desde la raíz del repo.
"""
import csv, sys
from pathlib import Path

MATRIX = Path(__file__).with_name('Cortetsu-4.0-matriz-Noctalia-r1.csv')

# Relectura F0 contra HEAD 63cbc102 de las 31 filas «Revisar» y las 20
# YA_EXISTE→ADAPTAR (48 únicas). Evidencia en F0-inventario.md.
F0 = {
 'UMB-01': 'SIN_BRECHA: CortetsuHypr.qml es el adaptador único sobre Quickshell.Hyprland',
 'UMB-02': 'BRECHA: el stream perdido se detecta (eventStreamLost) pero exige reiniciar el shell; Quickshell no reconecta',
 'UMB-03': 'POR_VERIFICAR: falta prueba de destino exacto con foco obsoleto',
 'SPL-01': 'EXPERIMENTO: sin cambio de evidencia',
 'HSM-01': 'BRECHA: no hay indicador de submap fuera del capturador de teclados',
 'HLS-01': 'BRECHA: no hay cambio de layout con estado confirmado',
 'SWM-01': 'SOLO_IDEA: Sway fuera de alcance; equivalente Hyprland = HSM-01',
 'SCR-01': 'BRECHA: sin indicador de layout scrolling',
 'XWAY-01': 'POR_VERIFICAR: CortetsuHypr expone xwayland; falta inspector',
 'XWAY-02': 'BRECHA: snapshot sin época propia del compositor (ligado a UMB-02)',
 'SPWS-01': 'SIN_BRECHA: Overview y WindowCard ya distinguen special:',
 'SPWS-02': 'SIN_BRECHA: CortetsuHyprActions.js escapa con luaString/legacyWorkspaceNameSafe',
 'SPWS-03': 'BRECHA: sin freshness por monitor (ligado a UMB-02)',
 'KBD-01': 'SIN_BRECHA: LED Bloq Mayús/Num en CortetsuHypr + CortetsuLockStatusPopup',
 'KBD-02': 'POR_VERIFICAR: un FileView por LED; falta generación coherente',
 'HMIN-01': 'POR_VERIFICAR: CortetsuHyprEventPolicy trata minimize; sin vista de restauración',
 'HMIN-02': 'BRECHA: no hay guardia explícita de foco tras acción fallida',
 'HMIN-03': 'POR_VERIFICAR: depende de HMIN-01',
 'SWSP-01': 'SOLO_IDEA: scratchpad Sway; equivalente special workspaces existe',
 'NAW-01': 'SOLO_IDEA: Niri fuera de alcance',
 'NAN-01': 'SIN_BRECHA: reducedMotion/motionScale en CortetsuConfig con owner único',
 'IIO-01': 'BRECHA: DisplayTransaction no ofrece rotación',
 'NRW-01': 'SOLO_IDEA: Niri; modo puntos del Hub pendiente de valor',
 'KIN-01': 'POR_VERIFICAR: coalescencia de eventos sin medición',
 'OVERVIEW-01': 'SIN_BRECHA: modules/overview implementa el mapa por monitor',
 'OVERVIEW-03': 'POR_VERIFICAR: teclado/pantallas pequeñas sin prueba nueva',
 'EXH32-taildrop-01': 'YA_EXISTE: portal FileChooser propio (config/portal/cortetsu.portal)',
 'EXH0041-reading-list-05': 'YA_EXISTE: portal FileChooser propio (config/portal/cortetsu.portal)',
 'EXH0041-niri-workspace-stack-01': 'SOLO_IDEA: Niri; equivalente Overview existe',
 'EXH0041-niri-workspace-stack-02': 'DESCARTAR: sin cambio',
 'EXH0041-niri-workspace-stack-03': 'POR_VERIFICAR: acciones por salida en CortetsuHyprActions',
 'KAO-01': 'SIN_BRECHA: EmojiSearch.js + Emojis.qml',
 'TR-04': 'SIN_BRECHA: Files.qml descarta respuestas de una consulta abandonada (startedFor)',
 'TIM-01': 'SIN_BRECHA: desktop-runtime-rs/pomodoro.rs es el owner único',
 'WCL-01': 'SIN_BRECHA: useTwelveHourClock en ClockUnitsSection',
 'WPS-01': 'SIN_BRECHA: acción «Fondo aleatorio» en Actions.qml',
 'CUS-01': 'SIN_BRECHA: Actions.qml configurable; argumentos libres fuera de política',
 'BCL-01': 'SIN_BRECHA: formato y fecha en ClockUnitsSection',
 'AGY-01': 'DESCARTAR_POLITICA: lanzar un CLI en un directorio configurable es shell/argumentos libres',
 'MED-01': 'SIN_BRECHA: idleInhibitWhenAudio en IdleMonitors/PowerSection',
 'BATW-01': 'SIN_BRECHA: CortetsuPower expone ready y estado desconocido',
 'SYSMON-01': 'SIN_BRECHA: tarjetas available/unavailableText en hardware',
 'PMAN-01': 'POR_VERIFICAR: ProcessesPage confirma kill; falta owner/unidad visible',
 'KAN-01': 'SIN_BRECHA: DisplayTransaction con preview y reversión',
 'AFN-01': 'SIN_BRECHA: SensorsPage muestra ventiladores sin asusctl',
 'PP-01': 'SIN_BRECHA: transacción compare-and-restore en hardware-runtime-rs/gamemode.rs',
 'NWD-01': 'SIN_BRECHA: DisplayTransaction con preview por monitor',
 'EXH29-pomodoro-01': 'SIN_BRECHA: owner pomodoro.rs',
}
F3 = {
 'TR-01': 'INTEGRADO lote1: estados ayuda/carga/error/resultado verificados; LauncherFilesFixture.qml',
 'TR-03': 'INTEGRADO lote1: limpia resultados de la consulta anterior al buscar; LauncherFilesFixture.qml',
 'UMB-02': 'INTEGRADO lote2: CortetsuHyprEventStream.qml reconecta .socket2 con backoff, época y resnapshot; HyprEventStreamFixture.qml',
 'XWAY-02': 'PARCIAL lote2: época del stream propio (fallback_epoch en inspect); falta época por snapshot',
 'SPWS-03': 'PARCIAL lote2: el stream propio refresca tras la pérdida; falta freshness por monitor',
}

def short(row_id):
    return row_id.split('::', 1)[1]

def main():
    rows = list(csv.DictReader(MATRIX.open(newline='', encoding='utf-8')))
    fields = [f for f in rows[0].keys() if f not in ('estado_f0', 'estado_f3')] + ['estado_f0', 'estado_f3']
    for r in rows:
        sid = short(r['id'])
        f0 = F0.get(sid)
        if f0 is None:
            f0 = 'EXCLUIDA_F4' if r['fase_candidata'].startswith('F4') else 'PENDIENTE: fuera de la relectura F0'
        r['estado_f0'] = f0
        r['estado_f3'] = F3.get(sid, '')
    unknown = set(F0) - {short(r['id']) for r in rows}
    if unknown:
        sys.exit(f'IDs desconocidos: {sorted(unknown)}')
    with MATRIX.open('w', newline='', encoding='utf-8') as out:
        w = csv.DictWriter(out, fieldnames=fields, lineterminator='\n')
        w.writeheader(); w.writerows(rows)

if __name__ == '__main__':
    main()
