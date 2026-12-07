import csv,sys,re
src,chf,out,head=sys.argv[1:5]
rows=list(csv.DictReader(open(src,encoding='utf-8-sig')))
fields=list(rows[0].keys())
ch=[l.strip() for l in open(chf) if l.strip()]
kw=re.compile(r'selector de archivos|file.?chooser',re.I)
new=['cortetsu_head_vigente','cambio_desde_snapshot','motivo_reclasificacion','politica_licencia']
for r in rows:
    r['cortetsu_head_vigente']=head
    h=sorted({c for c in ch if c in r['affected_files']})
    if h: r['cambio_desde_snapshot']='Revisar: archivos afectados cambiaron tras c24e4848 ('+', '.join(h)+')'
    elif kw.search(r['functionality']+' '+r['reason']): r['cambio_desde_snapshot']='Revisar: portal FileChooser propio activo desde 0d68e6bf/8d822996; posible YA_EXISTE'
    else: r['cambio_desde_snapshot']='Sin cambios en archivos citados'
    od,d=r['original_decision'],r['decision']
    if od=='YA_EXISTE': r['motivo_reclasificacion']='YA_EXISTE→ADAPTAR: el servicio existe; solo se adapta para cerrar la brecha descrita. Sin código nuevo si F0 confirma que no hay brecha.'
    elif od!=d: r['motivo_reclasificacion']=f'{od}→{d}: normalización de etiqueta, mismo significado'
    else: r['motivo_reclasificacion']=''
    L=r['license']
    if L in('MIT','CC0-1.0','MIT AND Apache-2.0','GPL-2.0-or-later','GPL-3.0-or-later'):
        r['politica_licencia']='Compatible con GPL-3.0-or-later (ADR-L1): copia permitida conservando avisos y registro en docs/PROVENANCE.md'
    elif L in('GPL-3.0-only','GPL-3.0'):
        r['politica_licencia']='Compatible (ADR-L1): copia permitida; los archivos derivados quedan GPL-3.0-only y se marcan con SPDX'
    elif L=='GPL-2.0-only':
        r['politica_licencia']='Incompatible con GPL-3.0 (ADR-L1): solo idea y comportamiento, sin copiar código ni assets'
    elif L.startswith('AGPL'):
        r['politica_licencia']='AGPL-3.0 (ADR-L1): solo idea y comportamiento hasta una decisión propia'
    else: r['politica_licencia']='Revisar licencia antes de cualquier uso'
w=csv.DictWriter(open(out,'w',encoding='utf-8',newline=''),fieldnames=fields+new,lineterminator='\n'); w.writeheader(); w.writerows(rows)
import collections
print(len(rows),collections.Counter(r['cambio_desde_snapshot'].split(':')[0] for r in rows),collections.Counter(r['politica_licencia'].split(':')[0] for r in rows),sum(1 for r in rows if r['motivo_reclasificacion']))
