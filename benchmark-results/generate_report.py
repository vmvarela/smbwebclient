#!/usr/bin/env python3
"""Regenerate the technical report from the retained benchmark ZIPs."""
from pathlib import Path
import sys, json, zipfile, re, statistics, os, math
from xml.sax.saxutils import escape
os.environ.setdefault("MPLCONFIGDIR", "/tmp/smbbench-mpl")
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.lib.enums import TA_LEFT, TA_CENTER
from reportlab.lib.units import mm
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer, Table, TableStyle, Image, PageBreak, KeepTogether

base=Path(sys.argv[1]); out=Path(sys.argv[2]); out.mkdir(parents=True,exist_ok=True)
runs={}
for p in sorted(base.glob("*.zip")):
    with zipfile.ZipFile(p) as z:
        data=json.loads(z.read("results.json"))
        env=z.read("environment.txt").decode(errors="replace")
        runs[p.stem.replace("run-","")]=(data,env)
ids=list(runs); assert len(ids)>=6
main_id=next(i for i in reversed(ids) if any(x["version"]=="2.9.1" for x in runs[i][0]["results"]))
main,env=runs[main_id]
default_id="53008939348"
legacy_cache=main_id!=default_id and any(x["version"]=="2.9.1" and x["operation"].startswith("download") for x in main["results"])
versions=["2.9.1","3.0.0","4.0.0-dev"]
labels=["2.9.1 · PHP 5","3.0.0 · PHP 8","4.0-dev · Zig"]
pal=["#927358","#54718d","#087e83"]
ops=["list100","list1000","download1MiB","download64MiB","upload1MiB","upload64MiB","delete1MiB","delete64MiB"]
names=["Listar 100 archivos","Listar 1.000 archivos","Descargar 1 MiB","Descargar 64 MiB","Subir 1 MiB","Subir 64 MiB","Borrar 1 MiB","Borrar 64 MiB"]
lookup={(x["version"],x["operation"]):x for x in main["results"]}
def get(v,o,k="p50_ms"): return lookup.get((v,o),{}).get(k)
def fmt(x,d=1):
    if x is None: return "N/D"
    return f"{x:,.{d}f}".replace(",","@").replace(".",",").replace("@",".")
def ratio(a,b): return a/b if a is not None and b else None
def rg(vals): return fmt(min(vals),2)+"–"+fmt(max(vals),2)+"×"
def cpu(e):
    m=re.search(r"Model name:\s+([^\n]+)",e)
    return m.group(1).strip() if m else "No registrado"
def runmap(data): return {(r["version"],r["operation"]):r["p50_ms"] for r in data["results"]}
def pairrange(op):
    return [runmap(data)[("3.0.0",op)]/runmap(data)[("4.0.0-dev",op)] for data,e in runs.values() if ("3.0.0",op) in runmap(data) and ("4.0.0-dev",op) in runmap(data)]
def ttfbrange():
    vals=[]
    for data,e in runs.values():
        d={(x["version"],x["operation"]):x["ttfb_p50_ms"] for x in data["results"]}
        vals.append(d[("3.0.0","download64MiB")]/d[("4.0.0-dev","download64MiB")])
    return vals
def peakrange():
    return [d["memory"]["3.0.0"]["sampled_peak_anon_MiB"]/d["memory"]["4.0.0-dev"]["sampled_peak_anon_MiB"] for d,e in runs.values()]
def cpu_short(e):
    return cpu(e).replace(" 64-Core Processor","").replace(" 80-Core Processor","").replace(" CPU @ 2.80GHz","").replace("INTEL(R)","Intel").replace("PLATINUM","Platinum").replace("(R)","")
count=len(runs); wins=sum(x>1 for x in pairrange("upload64MiB"))
listgain=ratio(get("2.9.1","list1000"),get("4.0.0-dev","list1000"))
listgain3=ratio(get("3.0.0","list1000"),get("4.0.0-dev","list1000"))
d1=ratio(get("3.0.0","download64MiB","ttfb_p50_ms"),get("4.0.0-dev","download64MiB","ttfb_p50_ms"))
mem=main["memory"]
memratio=mem["3.0.0"]["sampled_peak_anon_MiB"]/mem["4.0.0-dev"]["sampled_peak_anon_MiB"]
url="https://github.com/vmvarela/smbwebclient"
branch=url+"/tree/bench/three-generations"
rawbranch=branch+"/benchmark-results"
mode=("En 2.9.1, la descarga de 1 MiB solo fue válida usando caché local fría (opción documentada mediante subclase, sin modificar la fuente). La ruta directa devolvió 0 bytes y, aun con caché fría, la de 64 MiB falló: N/D. No son resultados de streaming histórico."
      if legacy_cache else "La descarga directa de 2.9.1 devolvió 0 bytes; no hay muestras válidas de esa operación histórica. No se asigna velocidad a un fallo.")
# Shared visual style, high-contrast color and labeled points.
plt.rcParams.update({"font.family":"DejaVu Sans","font.size":9,"axes.labelcolor":"#243a4a","axes.edgecolor":"#b9c9d0","xtick.color":"#435b69","ytick.color":"#243a4a","figure.facecolor":"white"})
def chart(path, selections, key, title, xlabel, log=False):
    fig,ax=plt.subplots(figsize=(7.1,2.4 if len(selections)<=2 else 3.2))
    offsets=np.linspace(-.19,.19,3)
    for i,v in enumerate(versions):
        for j,o in enumerate(selections):
            val=get(v,o,key)
            if val is None:continue
            y=j+offsets[i]
            ax.scatter(val,y,c=pal[i],s=62,zorder=3,label=labels[i] if j==0 else None)
            ax.annotate(fmt(val,1),(val,y),xytext=(6,0),textcoords="offset points",va="center",fontsize=8,color=pal[i],fontweight="bold")
    if log: ax.set_xscale("log")
    ax.set_yticks(range(len(selections)),[names[ops.index(o)] for o in selections]);ax.invert_yaxis()
    ax.set_ylim(len(selections)-.5,-.5);ax.margins(x=.16)
    ax.grid(axis="x",alpha=.22);ax.set_xlabel(xlabel);ax.spines[["top","right","left"]].set_visible(False)
    from matplotlib.lines import Line2D
    handles=[Line2D([0],[0],marker="o",color=pal[i],label=labels[i],linestyle="None",markersize=7) for i in range(3)]
    ax.legend(handles=handles,loc="upper center",bbox_to_anchor=(.5,1.22),ncol=3,frameon=False,fontsize=8)
    fig.subplots_adjust(left=.30,right=.92,top=.76,bottom=.22);fig.savefig(out/path,dpi=180,bbox_inches="tight",pad_inches=.08);plt.close(fig)
chart("listados.png",ops[:2],"p50_ms","Latencia","Tiempo mediano (ms; escala logarítmica)",True)
chart("transferencias.png",ops[2:6],"MiB_s_median","Transferencias","Rendimiento mediano (MiB/s; escala logarítmica)",True)
chart("borrado.png",ops[6:],"p50_ms","Borrado","Tiempo mediano (ms; escala logarítmica)",True)
def memorychart():
    fig,ax=plt.subplots(figsize=(7.1,2.6));xs=np.arange(3)
    for i,v in enumerate(versions):
        m=mem.get(v)
        if not m:continue
        for k,off,col in [("sampled_peak_anon_MiB",-.16,pal[i]),("sampled_peak_total_MiB",.16,"#d4e0e4")]:
            val=m[k];ax.bar(i+off,val,.29,color=col,edgecolor="#546c78" if off>0 else col)
            ax.text(i+off,val+1.6,fmt(val),ha="center",fontsize=8)
    ax.set_xticks(xs,labels);ax.set_ylabel("MiB");ax.set_ylim(0,max(m["sampled_peak_total_MiB"] for m in mem.values())*1.17);ax.grid(axis="y",alpha=.18);ax.spines[["right","top"]].set_visible(False)
    from matplotlib.patches import Patch
    ax.legend(handles=[Patch(color="#087e83",label="Anónima (color de versión)"),Patch(color="#d4e0e4",label="Total cgroup")],loc="upper center",bbox_to_anchor=(.5,1.24),ncol=2,frameon=False,fontsize=8)
    fig.tight_layout();fig.savefig(out/"memoria.png",dpi=180,bbox_inches="tight");plt.close(fig)
memorychart()
# Text and tables, shared between PDF and Markdown.
method=[
"El estudio compara el producto completo en su interfaz HTTP, no una operación de CPU aislada ni la velocidad intrínseca de Zig frente a PHP. Se fijó el código 2.9.1, 3.0.0 y el candidato 4.0 en desarrollo (RC2 más #47). El arnés vive únicamente en la rama bench/three-generations; no hay PR, merge ni publicación de versión.",
"Se utilizó un único servidor Samba 4.17.12 Debian por ejecución, con datos ficticios y autenticación alice de prueba. Los tres procesos HTTP comparten el espacio de red del contenedor Samba en una red Docker interna, sin puertos expuestos. El cliente curl entra en ese espacio mediante nsenter. La red es loopback: elimina variación WAN, no representa una LAN física o Internet. SMB2_02 a SMB3_11, firma obligatoria, sin SMB1 y sin seguir enlaces simbólicos.",
"Carpetas de 100 y 1.000 archivos; transferencias de 1 y 64 MiB de datos aleatorios idénticos dentro de cada ejecución; rutas separadas por versión. Un calentamiento no contado y 30 mediciones por listado, cinco por transferencia y borrado. Orden de versiones aleatorizado con semilla fija por repetición y solicitudes seriales. No se vació la caché del SO; la prueba representa uso caliente. Las comprobaciones de nombres exactos, SHA-256, existencia o ausencia y restauración están fuera del cronómetro.",
"curl time_total mide la respuesta HTTP completa; time_starttransfer, el primer byte de descarga. En PHP las subidas y borrados devuelven una redirección: no se mide cargar después el listado. La 4 devuelve JSON; las PHP devuelven HTML en listados y más bytes. No se mide renderizado, CSS, JS ni el tiempo completo percibido por el navegador. La latencia de subida al primer byte puede ser un 100 Continue y se excluye como indicador.",
"p50 es la mediana; p95 es el percentil por rango más próximo (en cinco muestras equivale al máximo). Las tasas son la mediana de tamaño/tiempo, en MiB/s (1 MiB = 1.048.576 bytes). Se rechazan respuestas incorrectas; no se convierten errores en ratios. Cgroup v2: memory.stat anon y memory.current muestreados cada 20 ms, incluyendo el proceso externo del legado; los máximos muestreados no son RSS exacta, pueden omitir picos más breves y el total incluye caché de archivos y memoria del kernel."
]
conclusions=[
f"El salto más sólido es la navegación: en {count} runners la 4 lista 1.000 archivos {rg(pairrange('list1000'))} más rápido frente a la 3, con ratios calculados en cada mismo runner. Frente a la 2.9.1, en el run de referencia la mejora es {fmt(listgain,1)}×. No atribuir íntegramente el factor a Zig: el volumen y formato de la respuesta, la arquitectura y el protocolo de acceso también cambian.",
f"Las descargas de 64 MiB empiezan antes: primer byte {rg(ttfbrange())} más rápido frente a la 3. En la 3 se crea primero un archivo temporal; en la 4 se transmite directamente. El tiempo total mejora de forma menos uniforme; una red real puede ser el límite. En 2.9.1, 1 MiB tardó aproximadamente 13 s usando el modo alternativo de caché y 64 MiB no se pudo validar.",
f"Subida de 1 MiB: la 4 gana de forma consistente frente a la 3 ({rg(pairrange('upload1MiB'))}). En 64 MiB, en cambio, gana {wins} de {count} ejecuciones; no se puede afirmar que todas las subidas sean más rápidas. El código de la 4 usa creación exclusiva y sincronización SMB antes del rename; la 3 delega el put de Icewind sin fsync explícito equivalente. Esta diferencia es una hipótesis de coste de durabilidad, no causalidad demostrada. Conviene perfilar la fase de escritura y la de flush separadamente, sin eliminar la protección.",
"El borrado no es funcionalmente equivalente: 2.9.1 y 3.0 eliminan el objeto; 4.0 guarda una copia local verificada, sincroniza y elimina por handle. Tras medir el borrado se recuperó cada archivo en la 4 y se comprobó su hash. Debe presentarse como coste de recuperabilidad, no como regresión del mismo algoritmo.",
f"El pico de memoria anónima muestreada es {rg(peakrange())} menor frente a la 3. La memoria total se reduce menos por la caché del sistema. Esto favorece el despliegue ligero, pero no permite extrapolar a concurrencia, NAS reales ni consumo del navegador.",
"Recomendación: priorizar una prueba de subida grande con almacenamiento controlado y desglose de tiempos, añadir una medición de concurrencia y probar sobre Windows SMB nativo antes de usar cifras comerciales universales. Mantener el enfoque de producto: acceso SMB local con un ejecutable, sin depender de PHP ni Docker. El presente informe documenta resultados de laboratorio, no una release estable ni una certificación."
]
def rows_table():
    outrows=[["Operación","2.9.1 p50 / p95 · n","3.0 p50 / p95 · n","4.0-dev p50 / p95 · n"]]
    for o,name in zip(ops,names):
        row=[name]
        for v in versions:
            x=lookup.get((v,o));row.append(f"{fmt(x['p50_ms'])} / {fmt(x['p95_ms'])} · {x['n']}" if x else "N/D (0)")
        outrows.append(row)
    return outrows
def tr_table():
    rows=[["Carga","2.9.1","3.0","4.0-dev"]]
    for o in ops[2:6]:rows.append([names[ops.index(o)]]+[fmt(get(v,o,"MiB_s_median"),2) for v in versions])
    return rows
def mem_table():
    rows=[["Métrica (MiB)"]+labels]
    for key,label in [("idle_anon_MiB","Anónima en reposo"),("idle_total_MiB","Total en reposo"),("sampled_peak_anon_MiB","Pico anónima"),("sampled_peak_total_MiB","Pico total")]:
        rows.append([label]+[fmt(mem.get(v,{}).get(key),2) for v in versions])
    return rows
def paired_table():
    rows=[["Run / CPU","Lista 1.000","TTFB 64 MiB","Subida 64 MiB","Pico anon."]]
    for rid,(d,e) in runs.items():
        m=runmap(d);x={(a["version"],a["operation"]):a["ttfb_p50_ms"] for a in d["results"]}
        rows.append([rid+"\n"+cpu_short(e),fmt(m[("3.0.0","list1000")]/m[("4.0.0-dev","list1000")],2)+"×",fmt(x[("3.0.0","download64MiB")]/x[("4.0.0-dev","download64MiB")],2)+"×",fmt(m[("3.0.0","upload64MiB")]/m[("4.0.0-dev","upload64MiB")],2)+"×",fmt(d["memory"]["3.0.0"]["sampled_peak_anon_MiB"]/d["memory"]["4.0.0-dev"]["sampled_peak_anon_MiB"],2)+"×"])
    return rows
def env_ident(e):
    vals=[]
    for line in e.splitlines():
        if line.startswith("/smbbench-"):vals.append(line)
    return vals
# PDF construction.
fontdir=Path("/usr/share/fonts/truetype/dejavu")
for name,file in [("DV","DejaVuSans.ttf"),("DVB","DejaVuSans-Bold.ttf"),("DVM","DejaVuSansMono.ttf")]:
    pdfmetrics.registerFont(TTFont(name,str(fontdir/file)))
pdfmetrics.registerFontFamily("DV",normal="DV",bold="DVB",italic="DV",boldItalic="DVB")
navy=colors.HexColor("#183344");teal=colors.HexColor("#087e83");sub=colors.HexColor("#49616e");line=colors.HexColor("#dce6e9");pale=colors.HexColor("#edf6f6")
styles={
"body":ParagraphStyle("body",fontName="DV",fontSize=9.4,leading=14,textColor=navy,spaceAfter=7),
"lead":ParagraphStyle("lead",fontName="DV",fontSize=12,leading=17,textColor=sub,spaceAfter=12),
"h1":ParagraphStyle("h1",fontName="DVB",fontSize=22,leading=27,textColor=navy,spaceBefore=5,spaceAfter=12),
"h2":ParagraphStyle("h2",fontName="DVB",fontSize=13,leading=17,textColor=teal,spaceBefore=10,spaceAfter=6),
"small":ParagraphStyle("small",fontName="DV",fontSize=7.8,leading=11,textColor=sub,spaceAfter=6),
"cell":ParagraphStyle("cell",fontName="DV",fontSize=8,leading=11,textColor=navy),
"headcell":ParagraphStyle("headcell",fontName="DVB",fontSize=8,leading=11,textColor=colors.white),
"cover":ParagraphStyle("cover",fontName="DVB",fontSize=34,leading=38,textColor=navy,spaceAfter=12),
"badge":ParagraphStyle("badge",fontName="DVB",fontSize=9.5,leading=13,textColor=teal,spaceAfter=12)}
story=[]
def P(t,style="body"):story.append(Paragraph(escape(t).replace("\n","<br/>"),styles[style]))
def H(t):P(t,"h1")
def S(t):P(t,"h2")
def T(rows,widths):
    body=[[Paragraph(escape(str(x)).replace("\n","<br/>"),styles["headcell" if i==0 else "cell"]) for x in row] for i,row in enumerate(rows)]
    t=Table(body,colWidths=widths,repeatRows=1,hAlign="LEFT");t.setStyle(TableStyle([("BACKGROUND",(0,0),(-1,0),navy),("ROWBACKGROUNDS",(0,1),(-1,-1),[colors.white,pale]),("VALIGN",(0,0),(-1,-1),"TOP"),("LEFTPADDING",(0,0),(-1,-1),7),("RIGHTPADDING",(0,0),(-1,-1),7),("TOPPADDING",(0,0),(-1,-1),6),("BOTTOMPADDING",(0,0),(-1,-1),6),("LINEBELOW",(0,0),(-1,-1),.3,line)]));story.append(t);story.append(Spacer(1,8))
def I(name,width=170*mm):
    from PIL import Image as PILImage
    with PILImage.open(out/name) as img: w,h=img.size
    story.append(Image(str(out/name),width=width,height=width*h/w));story.append(Spacer(1,4))
def PB():story.append(PageBreak())
# Page 1.
story.append(Spacer(1,14*mm));P("ESTUDIO DE INGENIERÍA  /  31 DICIEMBRE 2026","badge");P("smbwebclient","cover");P("Tres generaciones de acceso SMB desde el navegador","h1")
P("Comparativa reproducible de rendimiento entre la versión histórica PHP, la reescritura FrankenPHP y el candidato Zig. Informe técnico independiente, no material promocional.","lead")
T([["HALLAZGO","EVIDENCIA"],["Navegación 1.000 archivos",f"{fmt(listgain,1)}× frente a 2.9.1 · {rg(pairrange('list1000'))} frente a 3.0 en {count} runners"],["Primer byte de descarga 64 MiB",f"{rg(ttfbrange())} más rápido frente a 3.0"],["Pico de memoria anónima",f"{rg(peakrange())} menor frente a 3.0"],["Subida 64 MiB","4.0 gana en "+str(wins)+" de "+str(count)+" ejecuciones: resultado no uniforme"]],[55*mm,115*mm])
S("Lectura ejecutiva");P("La mayor mejora está en la navegación, el inicio de las descargas y la huella de memoria. El borrado recuperable añade coste que no existía en el borrado permanente anterior. No todas las operaciones son más rápidas.")
P(mode,"small");P(f"Run de referencia: {main_id} · {cpu_short(env)}. El informe conserva los datos y la evidencia experimental de todas las ejecuciones, incluidas las fallidas.","small")
PB()
# Page 2.
H("01 / Entorno reproducible")
P("La prueba ejecuta las tres generaciones contra un solo servidor y mantiene aislado el software histórico, que ya no recibe soporte de seguridad.")
T([["Versión","Implementación y runtime","Código fijado"],["2.9.1","Script PHP 5.6.40 + Apache, smbclient externo 4.5.16 Debian Stretch","bdef6b9f7c7aeb7701f05fc0abfdfdcde74e395e"],["3.0.0","FrankenPHP 1.1.5 + Caddy 2.7.6, PHP 8.3.7, Icewind 3.8.1, ext. smbclient 1.2.0dev / libsmbclient 4.17.12","925fcbd61f926d40ed663361e18e5fa1ad85907a"],["4.0-dev","Zig 0.17.1, libsmb2 7.0.0, x86_64-linux-musl, ReleaseSafe. RC2 más #47; no estable.","215968074a2e19b7a2bec8e772820c4198d5dc62"]],[25*mm,86*mm,59*mm])
S("Arquitectura de la prueba")
# Diagram vector-like simple grid, no ports exposed.
T([["Runner GitHub Actions · Ubuntu Linux x86_64"],["curl / Python · nsenter → namespace aislado"],["PHP 2.9.1 :18079      |      PHP 3.0 :18080      |      Zig 4.0 :18081"],["↓ SMB firmado por loopback (127.0.0.1:445) ↓"],["Samba 4.17.12 · recurso bench · SMB2_02–SMB3_11"],["Datos ficticios compartidos + almacenamiento local de papelera"]],[170*mm])
P(method[1]);P("La imagen histórica de 3.0 publicada en GHCR se verificó por la etiqueta OCI de revisión exacta. La versión 2.9.1 se reconstruyó desde el tag, usando PHP 5.6 y un repositorio Debian archivado cuya autenticidad se verificó con el keyring oficial. No se cambiaron los archivos fuente de ninguna versión.","small")
PB()
H("02 / Metodología y controles")
for t in method[2:]:P(t)
S("Cargas comunes y criterios de aceptación")
T([["Grupo","Repeticiones","Validación fuera de tiempo"],["Listados 100 / 1.000","30 por tamaño","Conjunto exacto de nombres esperados"],["Descarga 1 / 64 MiB","5 por tamaño","Tamaño exacto y SHA-256 de los bytes"],["Subida 1 / 64 MiB","5 por tamaño","Existencia, tamaño y SHA-256 en Samba"],["Borrado 1 / 64 MiB","5 por tamaño","Ausencia del archivo; en 4.0 además restauración y hash"]],[53*mm,31*mm,86*mm])
P("El script añade un calentamiento no medido por carga. Los fallos no se cuentan como tiempos rápidos. Las sondas de preflight verifican la autenticación y el listado antes de temporizar.","small")
PB()
H("03 / Latencia de operaciones")
P(f"Medianas y percentil 95 (milisegundos), tomadas del mismo run {main_id}. Cada celda muestra p50 / p95 · número de muestras válidas. Menos es mejor; N/D equivale a ninguna medición válida.")
T(rows_table(),[42*mm,43*mm,43*mm,42*mm])
I("listados.png")
P("Figura 1. Listado HTTP. Eje logarítmico para que las tres escalas puedan verse; cada punto es la mediana de los tiempos comprobados.","small")
P(f"Al listar 1.000 archivos, 2.9.1: {fmt(get('2.9.1','list1000'))} ms; 3.0: {fmt(get('3.0.0','list1000'))} ms; 4.0: {fmt(get('4.0.0-dev','list1000'))} ms. La versión 4.0 no devuelve el mismo peso de HTML: respuesta JSON mediana {fmt(get('4.0.0-dev','list1000','response_bytes_median'),0)} bytes frente a {fmt(get('3.0.0','list1000','response_bytes_median'),0)} de 3.0. No representa renderizado en el navegador.")
PB()
H("04 / Transferencias")
P("Tasa mediana en MiB/s para respuestas y archivos que superaron la verificación SHA-256. Más es mejor. La comparación es local y no es una promesa de velocidad sobre una red real.")
T(tr_table(),[56*mm,38*mm,38*mm,38*mm])
I("transferencias.png")
P("Figura 2. Caudal mediano de subida y descarga. Eje logarítmico.","small")
S("Primer byte en las descargas")
T([["TTFB en ms","2.9.1","3.0","4.0-dev"]]+[[names[ops.index(o)]]+[fmt(get(v,o,"ttfb_p50_ms"),2) for v in versions] for o in ops[2:4]],[56*mm,38*mm,38*mm,38*mm])
P(mode,"small")
P("La subida de 64 MiB es el punto débil observado en varias réplicas; no se atribuye sin perfilado a la escritura, el flush, el servidor ni al host. Véase página de robustez.")
PB()
H("05 / Borrado y memoria")
P("El método de borrado evolucionó: en las dos primeras versiones es permanente; en 4.0 genera una recuperación local. Por tanto, no es la misma operación.")
I("borrado.png",160*mm);P("Figura 3. Tiempo de confirmación de borrado. La verificación de restauración de 4.0 no está incluida en el cronómetro.","small")
T(mem_table(),[49*mm,40*mm,40*mm,41*mm])
I("memoria.png",155*mm);P("Figura 4. Pico de memoria muestreado de cada cgroup. La parte total incluye página de caché; el gráfico no suma ambas barras.","small")
PB()
H("06 / Robustez entre ejecuciones")
P(f"Se realizaron {count} ejecuciones independientes de v3 y v4, en distintos runners. Se comparan ratios dentro de cada máquina (tiempo 3 / tiempo 4; en memoria pico 3 / pico 4); no se promedian tiempos absolutos mezclando hardware. >1 favorece 4, <1 favorece 3.")
T(paired_table(),[63*mm,25*mm,28*mm,28*mm,26*mm])
S("Anomalías y evolución histórica")
P("Además del límite de muestras, hubo variabilidad entre hosts y un valor aislado de 461 ms en lista de 100 archivos de v4 en run 53008939348, con mediana 8,57 ms. No se descartó del dato crudo. Las cargas grandes en 4.0 muestran variación real: el resultado de subir 64 MiB no es uniformemente favorable.")
P("Los dos primeros intentos históricos fallaron al instalar paquetes Debian antiguos (404). PHP 7.4 arrancó pero devolvió listados vacíos, coherente con la semántica de variables de PHP 7 frente al script histórico. Los intentos de PHP 5 con claves de Stretch vencidas no se aceptaron; el entorno válido se construyó con el archivo principal firmado y el keyring Debian oficial. La fuente 2.9.1 no se parcheó.")
P(mode)
PB()
H("07 / Conclusiones y próximos pasos")
for title,t in zip(["Navegación","Descarga","Subida","Borrado","Memoria","Prioridades"],conclusions):S(title);P(t)
PB()
H("08 / Reproducción y evidencias")
P("Rama independiente de benchmark: "+branch)
P("Arnés: test/benchmark/run.sh, test/benchmark/study.py, workflow .github/workflows/benchmark-study.yml. Ejecutar bash test/benchmark/run.sh desde la rama, con Docker, Zig 0.17.1, Python 3.11+ y RUNNER_TEMP definido, en un Linux desechable. El pipeline es un único job Ubuntu; no fusionar ni desplegar el PHP histórico.")
S("Ejecuciones y datos crudos")
T([["Run GitHub Actions","CPU","ZIP conservado"]]+[[rid,cpu_short(e),"run-"+rid+".zip"] for rid,(d,e) in runs.items()],[42*mm,78*mm,50*mm])
P("Cada ZIP conserva results.json (muestras individuales, resultados resumidos, hashes, fallos), environment.txt (CPU, sistema, versiones y IDs de imagen), logs de contenedores y hash del ejecutable Zig. Datos persistentes: "+rawbranch,"small")
S("Identidades del run de referencia")
for item in env_ident(env):P(item,"small")
with zipfile.ZipFile(next(p for p in base.glob("*.zip") if p.stem.replace("run-","")==main_id)) as z:
    P("SHA-256 del binario Zig: "+z.read("zig-binary.sha256").decode().split()[0],"small")
P("No se realizaron mediciones físicas de red, cliente Windows nativo, concurrencia, consumo de navegador ni compresión (no existe en las tres generaciones). Las cifras solo respaldan los casos verificados en el laboratorio descrito.","small")
def footer(c,d):
    w,h=A4;c.setStrokeColor(line);c.line(20*mm,17*mm,w-20*mm,17*mm)
    c.setFont("DV",7.5);c.setFillColor(sub);c.drawString(20*mm,11*mm,"smbwebclient • Informe de rendimiento • 31.12.2026");c.drawRightString(w-20*mm,11*mm,str(d.page))
    if d.page>1:
        c.setFont("DVB",7.5);c.setFillColor(teal);c.drawString(20*mm,h-13*mm,"ESTUDIO TÉCNICO / EXPERIMENTO INDEPENDIENTE")
        c.setStrokeColor(line);c.line(20*mm,h-16*mm,w-20*mm,h-16*mm)
pdf=out/"smbwebclient-informe-rendimiento.pdf"
SimpleDocTemplate(str(pdf),pagesize=A4,leftMargin=20*mm,rightMargin=20*mm,topMargin=22*mm,bottomMargin=23*mm,title="smbwebclient - Comparativa de rendimiento",author="Estudio técnico para Víctor Varela").build(story,onFirstPage=footer,onLaterPages=footer)
# Markdown source with equivalent tables and evidence.
def md_table(rows):
    return "\n".join(["| "+" | ".join(str(x).replace("\n","<br>") for x in rows[0])+" |","| "+" | ".join("---" for x in rows[0])+" |"]+["| "+" | ".join(str(x).replace("\n","<br>") for x in row)+" |" for row in rows[1:]])
md=["# smbwebclient: estudio comparativo de rendimiento","**31 de diciembre de 2026 · Informe independiente**",f"Run principal: [{main_id}]({url}/actions/runs/{main_id}), {cpu_short(env)}. {count} ejecuciones independientes.", "## Entornos","- 2.9.1: PHP 5.6.40 Apache, smbclient 4.5.16 Debian; tag bdef6b9f7c7aeb7701f05fc0abfdfdcde74e395e.\n- 3.0.0: PHP 8.3.7 FrankenPHP 1.1.5, Icewind 3.8.1, libsmbclient 4.17.12; tag 925fcbd61f926d40ed663361e18e5fa1ad85907a.\n- 4.0-dev: Zig 0.17.1 ReleaseSafe Linux musl, libsmb2 7.0.0; commit 215968074a2e19b7a2bec8e772820c4198d5dc62. RC2 + #47, no estable.", "## Metodología",*method,"## Latencia (p50 / p95 · n, ms)",md_table(rows_table()),"![Listados](listados.png)","## Caudal (MiB/s)",md_table(tr_table()),"![Transferencias](transferencias.png)","### Primer byte de descarga (ms)",md_table([["Carga"]+labels]+[[names[ops.index(o)]]+[fmt(get(v,o,"ttfb_p50_ms"),2) for v in versions] for o in ops[2:4]]),mode,"## Borrado y memoria","![Borrado](borrado.png)",md_table(mem_table()),"![Memoria](memoria.png)","## Réplicas (ratio 3/4; >1 favorece 4)",md_table(paired_table()),"Los intentos 1–2 no instalaron el smbclient de Bullseye (404); PHP 7.4 del tercer intento no listó correctamente. Los intentos 4–5 usaron archivo Stretch pero tuvieron errores de firmas antiguas. La versión histórica funcionó con el archivo principal firmado y PHP5.6. No se modificó el código original. El control de run 53008939348 obtuvo listados/subidas/borrados históricos válidos pero descarga directa de cero bytes. No se incorpora como muestra válida.", "## Conclusiones", *[f"{i}. {t}" for i,t in enumerate(conclusions,1)],"## Evidencia y reproducción",f"Arnés: [rama bench/three-generations]({branch}). Ejecutar `bash test/benchmark/run.sh` en runner Linux desechable con Docker, Zig 0.17.1, Python 3.11+ y RUNNER_TEMP. No fusionar ni desplegar el PHP histórico.",*[f"- [Run {rid}]({url}/actions/runs/{rid}) · {cpu_short(e)} · [datos crudos](run-{rid}.zip)" for rid,(d,e) in runs.items()],"Las muestras, entorno, hashes y diagnósticos completos están en los ZIPs. No se publicó release, no se creó PR y no se cambió código de producción."]
(out/"informe.md").write_text("\n\n".join(md)+"\n")
print(pdf)
