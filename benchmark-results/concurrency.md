# smbwebclient — concurrencia y navegación bajo carga

## Resumen

La 4.0 completó las 40 tandas medidas (más calentamientos), 190 transferencias de 64 MiB verificadas por SHA-256 y 305 listados solapados válidos. Ningún fallo. La 3.0 validó los seis controles seriales con tres cuentas, pero no completó ninguna tanda bajo carga en dos runners: el primer experimento se canceló tras repetidos timeouts de 90 s, el segundo reprodujo 16 tandas fallidas con corte de 12 s y detención de cada condición después de dos errores. No se asigna velocidad a los timeouts.

El log de FrankenPHP/libsmbclient contiene `Bad talloc magic value - unknown value` y `Freed frame ../../source3/libsmb/libsmb_context.c:144, expected ../../source3/libsmb/cli_smb2_fnum.c:1963.` Son indicios de un problema interno en la pila antigua al concurrir, no una causa raíz demostrada ni una afirmación sobre todas las configuraciones.

## Metodología

- Run de referencia [53036664713](https://github.com/vmvarela/smbwebclient/actions/runs/53036664713) (AMD EPYC 9V74, entorno completo en el ZIP), v3.0.0 imagen publicada con revisión exacta y v4 código 215968074a2e19b7a2bec8e772820c4198d5dc62, Linux-musl Zig ReleaseSafe. Fuente de producción intacta.
- Un Samba 4.17.12 firmado, SMB2/3, red aislada loopback. Tres cuentas ficticias, nueve sesiones HTTP independientes por versión (cookie/token propio). 1, 4 y 8 transferencias simultáneas más una sesión dedicada a navegación. Cargas de subida/descarga/mixta: cada trabajador transfiere un archivo de 64 MiB; mezcla 50/50.
- Cinco rondas medidas por combinación, orden de versiones aleatorizado, calentamiento separado. Hash SHA-256 y nombres exactos del listado comprobados; solo listados cuyo intervalo se solapa con una transferencia. Caudal agregado = bytes lógicos transferidos / span de la tanda HTTP (incluye lanzamiento de curl, no comprobación SHA-256 posterior). Latencia HTTP individual excluye hash.
- 15 listados sin carga por versión. Pico cgroup v2 muestreado cada 20ms, anónimo y total (incluye cache/kernel), no RSS del navegador. Se reporta p50/p95 de los picos de cinco tandas, p95 equivale al máximo. En transferencias y listados p95 es rango más próximo; muestras dentro de cada tanda correlacionadas.
- Preflight serial por cuenta para ambas versiones, 12 transferencias válidas. Cortes 12 s en la segunda ejecución; dos fallos por condición/versión detienen más intentos para preservar el resto. Primera ejecución corte 90 s y cancelación job; [diagnóstico](concurrency-first-run.md). El job aparece rojo a propósito por errores de la 3.0, no por fallo de la 4.0.

## Resultados

Listados de 1.000 archivos en reposo, p50/p95 ms: 3.0 = 325,20 / 374,66; 4.0 = 23,63 / 157,48 (15 muestras cada una). La 4.0 mantiene la respuesta mediana por debajo de 129 ms con ocho transferencias y los p95 por debajo de 345 ms en estas cargas. El mayor pico anónimo observado fue 20,40 MiB; total 33,94 MiB.

| Transf. concurrentes | Carga | Caudal agregado p50 MiB/s | Transferencia p50/p95 ms (n) | Listado p50/p95 ms (n) | Pico anónimo p50/p95 MiB | Pico total p50/p95 MiB |
|---:|---|---:|---:|---:|---:|---:|
| 1 | Subida | 117,98 | 454,49 / 557,61 (5) | 27,30 / 183,70 (28) | 2,64 / 2,87 | 4,98 / 5,98 |
| 1 | Descarga | 187,12 | 179,91 / 181,10 (5) | 28,79 / 88,87 (22) | 3,44 / 3,68 | 6,12 / 6,59 |
| 4 | Subida | 180,09 | 1254,58 / 1408,94 (20) | 58,70 / 305,23 (31) | 7,89 / 8,39 | 15,88 / 16,93 |
| 4 | Descarga | 175,22 | 276,36 / 309,23 (20) | 82,25 / 180,90 (33) | 8,98 / 9,45 | 18,05 / 20,52 |
| 4 | Mixta | 184,68 | 632,58 / 1151,16 (20) | 72,31 / 174,75 (33) | 10,40 / 10,80 | 15,12 / 15,69 |
| 8 | Subida | 186,07 | 2209,83 / 2576,22 (40) | 103,29 / 344,25 (49) | 16,59 / 17,36 | 28,44 / 31,34 |
| 8 | Descarga | 169,58 | 544,04 / 577,79 (40) | 128,43 / 193,07 (60) | 18,88 / 19,61 | 29,88 / 33,94 |
| 8 | Mixta | 186,28 | 1015,07 / 2350,91 (40) | 98,43 / 244,64 (49) | 18,32 / 20,40 | 26,45 / 29,10 |

La 3.0 no dispone de mediciones comparables bajo carga: N/D en todas las combinaciones, 16 intentos fallidos en esta ejecución incluyendo calentamientos. Los controles seriales sí completaron ambas direcciones con las tres cuentas y los listados baseline. No extrapolar a todos los despliegues ni inferir proporciones de velocidad frente a una prueba fallida.

## Evaluación

La 4.0 conserva navegación funcional y memoria acotada en este escenario. Aumentar de cuatro a ocho transferencias no duplica el rendimiento: caudal agregado en subida 180→186 MiB/s, y en descarga 175→170 MiB/s, consistente con un límite del entorno; no se ha aislado red, disco, CPU ni Samba. La latencia bajo carga sube, pero sigue siendo baja en términos absolutos. No hay evidencia que justifique introducir pooling, colas ni aumentar buffers para 4.0.0. Para cargas mucho mayores o redes reales, validar con un NAS/Windows nativo antes de extrapolar. No se cambió código de producción ni se creó PR.

## Evidencia

- [Run de referencia](https://github.com/vmvarela/smbwebclient/actions/runs/53036664713), `concurrency-run-53036664713.zip` SHA-256 d4866bb9697afa6bc50ad9815b4d3e34001b26c34d66d415a710bd0e71ec0816.
- [Run inicial](https://github.com/vmvarela/smbwebclient/actions/runs/53032383439), cancelado; diagnóstico separado.
- Ejecutar `bash test/benchmark/run.sh` en la rama bench/concurrency con Docker, Zig 0.17.1 y Python 3.11+ en entorno desechable.
