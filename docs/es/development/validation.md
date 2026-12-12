# Verificación

## Código actual · 0.271.0-dev

Esta versión reúne los pasos de memoria en dimensiones de longitud uno de productos generalizados. Las nuevas referencias de NumPy 2.5.5 aprobaron 1.680 casos y 34.032 comprobaciones. Pasaron las suites mantenidas y 799 bloques Lua de documentación. ASan y UBSan aprobaron 181 referencias acumuladas con 123 objetos instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

Probamos los cuatro productos generalizados con lotes transpuestos,
entradas con difusión y dimensiones vacías o de longitud uno. En la versión
0.270, 88 de 1.680 casos con entradas `int16` tenían pasos de memoria
incorrectos. Los 1.680 ya coinciden con NumPy 2.5.5 y 2.6.0rc1.
Consulta [dimensiones de longitud uno](../vector_products.md#dimensiones-de-longitud-uno).

## LuaRay 0.270.0-dev

Esta versión reúne productos generalizados, búferes de conversión, iteración plana, clases de escalares, SFC64 y Philox. Con NumPy 2.5.5 como referencia pasaron 6.868 casos nuevos y 174.915 comprobaciones. Pasaron las suites mantenidas y 797 bloques Lua de documentación. ASan y UBSan no detectaron errores en 180 pruebas de referencia acumuladas con 123 archivos objeto instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

### Comparaciones directas

De los 6.868 casos nuevos, 6.866 coincidieron directamente con cada referencia.
En dos casos complejos de `vecmat`, NumPy 2.5.5 y 2.6.0rc1 dieron valores
distintos al cambiar solo el orden de almacenamiento de la salida. LuaRay
conserva los pasos de memoria de Fortran y calcula la contracción del vector
conjugado. Las comprobaciones anteriores incluyen esos dos controles con
`einsum` y `vecmat` en orden C.

Repetimos por separado la muestra de 90 ufuncs que se detalla abajo.
Con la configuración de CPU predeterminada coincidieron 4.999 de 5.007
entradas aceptadas por NumPy 2.5.5 y 5.006 de 5.011 por 2.6.0rc1. Las cuatro
tablas de resultados se mantuvieron idénticas a las de la versión 0.264,
incluidas las pruebas con ciertas funciones de CPU desactivadas.

El [inventario](../api_inventory.md) abarca 675 nombres. LuaRay expone 593
elementos invocables y diez clases abstractas de escalares. Una excepción se
traduce a errores de Lua y faltan 71 nombres. Estas cifras solo indican
disponibilidad.

## LuaRay 0.264.0-dev

Pasaron todas las pruebas mantenidas y 781 ejemplos en Lua. Con los ajustes
de CPU indicados abajo, la nueva batería de NumPy 2.5.5 pasó 1.950 casos
y 24.014 comprobaciones. ASan y UBSan no detectaron errores al ejecutar las
174 baterías de referencia con 120 archivos objeto instrumentados. La
detección de fugas estaba desactivada y la instrumentación solo cubrió
parte de las dependencias.

### ¿Cuánto coinciden las ufuncs con NumPy?

LuaRay incorpora `reduce` para 25 operaciones binarias más. De ellas, 22
también incorporan `accumulate` y `reduceat`. Consulta el [ejemplo de saldo acumulado](../binary_math.md#reducir-valores-en-orden).

Probamos 6.032 entradas en 90 ufuncs y diez formas de invocarlas. La tabla
cuenta solo las entradas que acepta cada versión de NumPy. Con la configuración
predeterminada de 2.5.5, LuaRay conservó los 4.527 aciertos de 0.263 y sumó
472. Coincidieron los 278 casos acumulados y los 278 por segmentos. Las ocho
diferencias aparecieron en `reduce` con `arctan2` (5), `power` (2) y `ldexp` (1).

| Referencia de NumPy | CPU predeterminada | Algunas funciones de CPU desactivadas |
| --- | ---: | ---: |
| 2.5.5 | 4.999 / 5.007 | 5.007 / 5.007 |
| 2.6.0rc1 | 5.006 / 5.011 | 5.007 / 5.011 |

En este equipo x86-64 los resultados cambiaron al ajustar solo la variable
`NPY_DISABLE_CPU_FEATURES=X86_V4,AVX512_ICL,AVX512_SPR` en NumPy. Por ejemplo,
elevar a potencia de izquierda a derecha con `[2.0, 3.0, 2.0, 1.0]` da 64.
NumPy 2.5.5 devolvió 2 por defecto y 64 al desactivar esas funciones.
Con 2.6.0rc1, la única diferencia de reducción apareció en `ldexp` con la
configuración predeterminada. La candidata también acepta cuatro casos de
`positive` con booleanos que LuaRay y 2.5.5 rechazan.

Comparamos dimensiones, dtype y valores, incluidos el signo del cero y los
NaN. Para cada componente de punto flotante usamos una tolerancia relativa
de ocho veces el épsilon de máquina del tipo. Estos resultados solo describen
las entradas probadas.

De las 1.025 entradas que rechazó 2.5.5, LuaRay lanzó errores en 1.003.
En las 22 restantes, NumPy rechazó las entradas de `ldexp.accumulate` y
`ldexp.reduceat`. LuaRay deja esos métodos sin exponer. Solo comprobamos el
rechazo, sin comparar clases de error ni mensajes. En llamadas con máscara
usamos una salida del mismo tipo que la primera entrada en ambos motores.

Los 1.950 casos adicionales del primer párrafo también prueban rechazos,
máscaras, vistas y salidas solapadas. Pasaron todos con ambas referencias
al desactivar las funciones indicadas. Con la configuración predeterminada
coincidieron 1.948 con 2.5.5 y 1.949 con 2.6.0rc1. Las dos muestras se solapan.

También probamos filas en ambos sentidos con 8.191, 8.192, 8.193, 8.194
y 16.387 elementos para comprobar el límite del búfer de conversión de 8.192
elementos. Los 440 casos coincidieron con 2.5.5 en dimensiones, dtype y valores.

## LuaRay 0.263.0-dev

Esta versión reúne reducciones, acumulaciones y reducciones por tramos para AND, OR, XOR, máximo común divisor y mínimo común múltiplo. Las nuevas referencias de NumPy 2.5.5 aprobaron 2,945 casos y 49,559 comprobaciones. Pasaron las suites mantenidas y 777 bloques Lua de documentación. ASan y UBSan aprobaron 173 referencias acumuladas con 119 objetos instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

Los mismos 2,945 casos pasaron con NumPy 2.6.0rc1. Las pruebas cubren
vistas transpuestas e invertidas, conversiones, máscaras, ejes vacíos,
índices repetidos y salidas solapadas. Consulta los
[ejemplos de reducción](../binary_math.md#reducir-enteros-por-eje).

## LuaRay 0.262.0-dev

Esta versión reúne lectura por anchos, tratamiento del pie, espacios Unicode y columnas negativas. Las nuevas referencias de NumPy 2.5.5 aprobaron 832 casos y 9,872 comprobaciones. Pasaron las suites mantenidas y 773 bloques Lua de documentación. ASan y UBSan aprobaron 172 referencias acumuladas con 118 objetos instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

### Comparación con dos versiones de NumPy

Con cada versión pasaron 1,092 casos del núcleo. Se compararon las dimensiones,
el tipo y los bytes de siete operaciones, incluidas la suma por eje y la
multiplicación de matrices, sobre 13 tipos, vistas invertidas, transpuestas
y entradas vacías.

Con 2.6.0rc1 pasaron 777 casos de [`minmax` y `top_k`](../along_axis.md).
También se regeneraron 18 suites recientes con la candidata y pasaron
2,892 casos con 86,655 comprobaciones. El inventario de la candidata detectó
588 nombres invocables de 677. Los casos de las distintas versiones se solapan.

Con PCG64, semilla 42 y `lam = 1e12`, LuaRay reprodujo las 4,096 muestras
de Poisson de la estable. Coincidieron 1,287 posiciones con la candidata.
Los índices en los empates de `top_k` también pueden variar.

## LuaRay 0.259.0-dev

Esta versión reúne lectura de booleanos, enteros, complejos y cadenas. Las nuevas referencias de NumPy 2.5.5 aprobaron 587 casos y 7,993 comprobaciones. Pasaron las suites mantenidas y 765 bloques Lua de documentación. ASan y UBSan aprobaron 169 referencias acumuladas con 117 objetos instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.256.0-dev

Esta versión reúne PCG64DXSM y lectura de flotantes con campos faltantes. Las nuevas referencias de NumPy 2.5.5 aprobaron 302 casos y 19,051 comprobaciones. Pasaron las suites mantenidas y 759 bloques Lua de documentación. ASan y UBSan aprobaron 166 referencias acumuladas con 117 objetos instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.254.0-dev

Esta versión reúne secuencias crudas PCG64, estado exacto, saltos e identidad de semilla. Las nuevas referencias de NumPy 2.5.5 aprobaron 448 casos y 18,472 comprobaciones. Pasaron las suites mantenidas y 755 bloques Lua de documentación. ASan y UBSan aprobaron 164 referencias acumuladas con 117 objetos instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.250.0-dev

Esta versión reúne listas de entropía, pools de SeedSequence y contadores de hijos compartidos. Las nuevas referencias de NumPy 2.5.5 aprobaron 222 casos y 15,712 comprobaciones. Pasaron las suites mantenidas y 749 bloques Lua de documentación. ASan y UBSan aprobaron 160 referencias acumuladas con 117 objetos instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.247.0-dev

Esta versión reúne reglas de punto flotante para float16 y divmod, y generadores PCG64 hijos. Las nuevas referencias de NumPy 2.5.5 aprobaron 501 casos y 15,555 comprobaciones. Pasaron las suites mantenidas y 743 bloques Lua de documentación. ASan y UBSan aprobaron 157 referencias acumuladas con 117 objetos instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.244.0-dev

Esta versión reúne reglas de punto flotante, destinos de advertencias y operadores de ndarray. Las nuevas referencias de NumPy 2.5.5 aprobaron 340 casos y 4,904 comprobaciones. Pasaron las suites mantenidas y 741 bloques Lua de documentación. ASan y UBSan aprobaron 154 referencias acumuladas con 115 objetos instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.241.0-dev

Esta versión reúne mapeo de archivos abiertos y carga y creación de NPY mapeados. Las nuevas referencias de NumPy 2.5.5 aprobaron 508 casos y 16,133 comprobaciones. Pasaron las suites mantenidas y 735 bloques Lua de documentación. ASan y UBSan aprobaron 151 referencias acumuladas con 114 objetos instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.238.0-dev

Esta versión reúne opciones de ufuncs enteras, consulta de firmas y arrays mapeados sobre archivos POSIX. Las nuevas referencias de NumPy 2.5.5 aprobaron 928 casos y 12,815 comprobaciones. Pasaron las suites mantenidas y 731 bloques Lua de documentación. ASan y UBSan aprobaron 148 referencias acumuladas con 114 objetos instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.235.0-dev

Esta versión reúne conversión, orden de memoria, dtype numérico de salida y firmas explícitas en ufuncs. Las nuevas referencias de NumPy 2.5.5 aprobaron 1,167 casos y 14,746 comprobaciones. Pasaron las suites mantenidas y 727 bloques Lua de documentación. ASan y UBSan aprobaron 145 referencias acumuladas con 112 objetos instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.232.0-dev

Esta versión reúne planificación voraz y exhaustiva de contracciones de Einstein y ejecución de rutas nativas. Las nuevas referencias de NumPy 2.5.5 aprobaron 944 casos y 16,365 comprobaciones. Pasaron las suites mantenidas y 721 bloques Lua de documentación. ASan y UBSan aprobaron 142 referencias acumuladas con 112 objetos instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.230.0-dev

Esta versión reúne consulta de capacidades de Array API en CPU y funciones Lua con broadcasting. Las nuevas referencias de NumPy 2.5.5 aprobaron 304 casos y 4,301 comprobaciones. Pasaron las suites mantenidas y 717 bloques Lua de documentación. ASan y UBSan aprobaron 140 referencias acumuladas con 112 objetos instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.228.0-dev

Esta versión reúne reducciones y acumulaciones de ufuncs lógicas y cociente y residuo de polinomios. Las nuevas referencias de NumPy 2.5.5 aprobaron 1,340 casos y 25,923 comprobaciones. Pasaron las suites mantenidas y 713 bloques Lua de documentación. ASan y UBSan aprobaron 138 referencias acumuladas con 112 objetos instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.226.0-dev

Esta versión reúne actualizaciones ufunc en orden de índices y acumulaciones de extremos numéricos y temporales. Las nuevas referencias de NumPy 2.5.5 aprobaron 1,263 casos y 23,244 comprobaciones. Pasaron las suites mantenidas y 709 bloques Lua de documentación. ASan y UBSan aprobaron 136 referencias acumuladas con 112 objetos instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.224.0-dev

Esta versión reúne descriptores ufunc, productos exteriores, reducciones tipadas y resolución de dtypes sin ejecutar la operación. Las nuevas referencias de NumPy 2.5.5 aprobaron 981 casos y 10,942 comprobaciones. Pasaron las suites mantenidas y 705 bloques Lua de documentación. ASan y UBSan aprobaron 134 referencias acumuladas con 112 objetos instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.222.0-dev

Esta versión reúne formato de enteros, metadatos temporales, clasificación de escalares y descriptores dtype invocables. Las nuevas referencias de NumPy 2.5.5 aprobaron 1,511 casos y 8,230 comprobaciones. Pasaron las suites mantenidas y 701 bloques Lua de documentación. ASan y UBSan aprobaron 132 referencias acumuladas con 112 objetos instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.220.0-dev

Esta versión reúne directorios y metadatos ZIP64, entrada Deflate nativa por bloques y compatibilidad de archivos de arrays. Las nuevas referencias de NumPy 2.5.5 aprobaron 33 casos y 1,301 comprobaciones. Pasaron las suites mantenidas y 695 bloques Lua de documentación. ASan y UBSan aprobaron 130 referencias acumuladas con 112 objetos instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.219.0-dev

Esta versión reúne archivos NPZ almacenados y comprimidos con Deflate, sumas de comprobación y acceso diferido a los arrays. Las nuevas referencias de NumPy 2.5.5 aprobaron 65 casos y 1,923 comprobaciones. Pasaron las suites mantenidas y 695 bloques Lua de documentación. ASan y UBSan aprobaron 129 referencias acumuladas con 112 objetos instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.217.0-dev

Esta versión reúne visualización de arrays, opciones de impresión temporales, alineación de números reales y complejos y representaciones de arrays. Las nuevas referencias de NumPy 2.5.5 aprobaron 1,826 casos y 2,114 comprobaciones. Pasaron las suites mantenidas y 691 bloques Lua de documentación. ASan y UBSan aprobaron 127 referencias acumuladas con 111 objetos instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.215.0-dev

Esta versión reúne exportación de texto, formatos por columna y formato explícito de punto flotante con Dragon4. Las nuevas referencias de NumPy 2.5.5 aprobaron 2,562 casos y 5,007 comprobaciones. Pasaron las suites mantenidas y 685 bloques Lua de documentación. ASan y UBSan aprobaron 125 referencias acumuladas con 111 objetos instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.213.0-dev

Esta versión reúne tablas con comillas y campos multilínea, convertidores de columna y dtypes temporales de loadtxt. Las nuevas referencias de NumPy 2.5.5 aprobaron 870 casos y 12,321 comprobaciones. Pasaron las suites mantenidas y 681 bloques Lua de documentación. ASan y UBSan aprobaron 123 referencias acumuladas con 109 objetos instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.211.0-dev

Esta versión reúne iteración anidada con buffers, conversiones Unicode al orden nativo y lectura numérica con loadtxt. Las nuevas referencias de NumPy 2.5.5 aprobaron 1,338 casos y 172,228 comprobaciones. Pasaron las suites mantenidas y 677 bloques Lua de documentación. ASan y UBSan aprobaron 121 referencias acumuladas con 109 objetos instrumentados. La detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.208.0-dev

La [guía del iterador ndarray](../nditer.md) cubre operandos anidados escribibles. La comparación con
NumPy 2.5.5 aprobó 588 casos y 52 581 comprobaciones. Pasaron
las suites mantenidas y los 671 bloques Lua de documentación. ASan y UBSan
aprobaron 118 referencias acumuladas con 109 objetos instrumentados. La
detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.207.0-dev

La [guía del iterador ndarray](../nditer.md) cubre iteradores anidados de solo lectura. La comparación con
NumPy 2.5.5 aprobó 436 casos y 102 580 comprobaciones. Pasaron
las suites mantenidas y los 669 bloques Lua de documentación. ASan y UBSan
aprobaron 117 referencias acumuladas con 109 objetos instrumentados. La
detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.206.0-dev

La [guía del iterador ndarray](../nditer.md) cubre reducciones por eje con buffers. La comparación con
NumPy 2.5.5 aprobó 822 casos y 45 000 comprobaciones. Pasaron
las suites mantenidas y los 667 bloques Lua de documentación. ASan y UBSan
aprobaron 116 referencias acumuladas con 109 objetos instrumentados. La
detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

En 14 casos con máscara, NumPy 2.5.5 escribió una selección distinta de la
máscara por broadcasting. LuaRay comprobó los destinos con un control de
NumPy sin máscara y aplicó la máscara por separado. Las trazas originales
de escritura se conservaron en la evidencia de referencia.

## LuaRay 0.205.0-dev

La [guía del iterador ndarray](../nditer.md) cubre reducciones escalares con buffers. La comparación con
NumPy 2.5.5 aprobó 360 casos y 14 556 comprobaciones. Pasaron
las suites mantenidas y los 665 bloques Lua de documentación. ASan y UBSan
aprobaron 115 referencias acumuladas con 109 objetos instrumentados. La
detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.204.0-dev

La [guía del iterador ndarray](../nditer.md) cubre vistas del recorrido y proyección de ejes lógicos. La comparación con
NumPy 2.5.5 aprobó 391 casos y 17 725 comprobaciones. Pasaron
las suites mantenidas y los 663 bloques Lua de documentación. ASan y UBSan
aprobaron 114 referencias acumuladas con 109 objetos instrumentados. La
detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.203.0-dev

La [guía del iterador ndarray](../nditer.md) cubre escritura por bloques con máscaras. La comparación con
NumPy 2.5.5 aprobó 447 casos y 11 237 comprobaciones. Pasaron
las suites mantenidas y los 661 bloques Lua de documentación. ASan y UBSan
aprobaron 113 referencias acumuladas con 109 objetos instrumentados. La
detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.202.0-dev

La [guía del iterador ndarray](../nditer.md) cubre buffers escribibles y escritura por bloques. La comparación con
NumPy 2.5.5 aprobó 594 casos y 23 950 comprobaciones. Pasaron
las suites mantenidas y los 659 bloques Lua de documentación. ASan y UBSan
aprobaron 112 referencias acumuladas con 109 objetos instrumentados. La
detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.201.0-dev

La [guía del iterador ndarray](../nditer.md) cubre bloques contiguos e inicialización diferida. La comparación con
NumPy 2.5.5 aprobó 372 casos y 22 059 comprobaciones. Pasaron
las suites mantenidas y los 657 bloques Lua de documentación. ASan y UBSan
aprobaron 111 referencias acumuladas con 109 objetos instrumentados. La
detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.200.0-dev

La [guía del iterador ndarray](../nditer.md) cubre buffers de solo lectura y bloques con rangos. La comparación con
NumPy 2.5.5 aprobó 725 casos y 55 750 comprobaciones. Pasaron
las suites mantenidas y los 655 bloques Lua de documentación. ASan y UBSan
aprobaron 110 referencias acumuladas con 109 objetos instrumentados. La
detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

Los 24 casos con buffers y seguimiento de índices compararon los índices con
un recorrido independiente sin buffers. NumPy 2.5.5 devolvió coordenadas
atrasadas o índices planos inválidos. Los datos provinieron de su recorrido con buffers.

## LuaRay 0.199.0-dev

La [guía del iterador ndarray](../nditer.md) cubre operandos solapados y excepciones elemento a elemento. La comparación con
NumPy 2.5.5 aprobó 300 casos y 5 092 comprobaciones. Pasaron
las suites mantenidas y los 653 bloques Lua de documentación. ASan y UBSan
aprobaron 109 referencias acumuladas con 109 objetos instrumentados. La
detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.198.0-dev

La [guía del iterador ndarray](../nditer.md) cubre temporales escribibles y escritura diferida. La comparación con
NumPy 2.5.5 aprobó 459 casos y 16 171 comprobaciones. Pasaron
las suites mantenidas y los 651 bloques Lua de documentación. ASan y UBSan
aprobaron 108 referencias acumuladas con 109 objetos instrumentados. La
detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.197.0-dev

La [guía del iterador ndarray](../nditer.md) cubre conversiones de solo lectura, alineación y dtypes comunes. La comparación con
NumPy 2.5.5 aprobó 883 casos y 25 849 comprobaciones. Pasaron
las suites mantenidas y los 649 bloques Lua de documentación. ASan y UBSan
aprobaron 107 referencias acumuladas con 108 objetos instrumentados. La
detección de fugas estaba desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.196.0-dev

La [guía de rangos](../nditer.md) cubre 894 casos de rangos y controles.
Aprobaron 18 760 comprobaciones. Los resultados originales de NumPy difieren
en 270 casos con índices. Cada uno usa como referencia el tramo de un recorrido
completo ejecutado por separado. Pasaron las suites mantenidas, 161 archivos
congelados y 647 bloques de documentación. ASan y UBSan aprobaron 106 archivos
acumulados con 108 objetos instrumentados. La detección de fugas estaba
desactivada y la instrumentación de dependencias fue parcial.

## LuaRay 0.195.0-dev

La [guía del iterador ndarray](../nditer.md) cubre mapas de ejes y salidas.
La comparación con NumPy 2.5.5 aprobó 732 casos y 61 455 comprobaciones.
Pasaron las suites mantenidas y 645 bloques Lua en 200 páginas. ASan y UBSan
aprobaron con 108 objetos instrumentados y 105 archivos acumulados. La detección
de fugas estaba desactivada y las dependencias recibieron instrumentación parcial.

## LuaRay 0.194.0-dev

La [guía de iteración con vistas ndarray](../nditer.md) describe las vistas
sin buffers y la escritura directa. La comparación con NumPy 2.5.5 aprobó
1 405 casos y 90 012 comprobaciones. También pasaron las suites de C y Lua
y los 643 bloques Lua de 200 páginas de la documentación.

ASan y UBSan aprobaron con 108 objetos instrumentados y 104 archivos de
referencia acumulados. La detección de fugas estaba desactivada y las
dependencias enlazadas recibieron instrumentación parcial.

## LuaRay 0.193.0-dev

La [guía de desplazamientos por días hábiles](../business_day_offset.md) explica
la nueva operación. Aprobaron 579 casos y 8 670 comprobaciones diferenciales
con NumPy 2.5.5. También aprobaron 82 suites nativas, 165 suites Lua, 7 programas
públicos y 639 bloques de documentación en 198 páginas.

La auditoría con ASan/UBSan aprobó con 105 objetos instrumentados y 103 archivos
acumulados de referencia. También aprobaron los 161 archivos congelados en la compilación regular.
Las dependencias enlazadas recibieron instrumentación parcial y la detección
de fugas estaba desactivada.

## LuaRay 0.192.0-dev

| Prueba | Alcance |
| --- | --- |
| Regresiones mantenidas | 82 suites nativas y 164 suites Lua |
| Ejemplos públicos | 7 programas Lua |
| Documentación | 635 bloques Lua en 196 páginas en inglés y español |
| Corpus diferencial congelado | 161 archivos de pruebas, más referencias de aleatoriedad y formato |
| Corpus diferencial acumulado | 102 archivos de pruebas, incluidos 19 añadidos desde la 0.173 |
| ASan y UBSan | 105 objetos instrumentados, suites mantenidas y los 102 archivos acumulados |

Los 19 archivos nuevos de referencia NumPy 2.5.5 reúnen **35 427 casos**
y **2 442 877 comprobaciones**. Los [cambios en 0.192](../release_192.md)
enlazan cada función con su guía y alcance probado. El
[inventario de API](../api_inventory.md) registra la disponibilidad de
675 nombres.

Los sanitizadores instrumentaron 73 unidades de biblioteca, 31 pruebas
nativas y el ejecutor de Lua. Las dependencias enlazadas recibieron
instrumentación parcial. La detección de fugas estaba desactivada.
El JSON de verificación registra el alcance exacto y la huella del código
ejecutable.

## Repetir las pruebas

Desde el directorio del código fuente, ejecuta:

```sh
make -j4 full-test
make examples
node docs/scripts/check-examples.mjs
make reference-test
```

El comprobador de ejemplos usa Node.js para extraer el código Lua y ejecutarlo
con el módulo compilado. `reference-test` descarga el paquete 0.116, verifica su
SHA-256 y guarda las pruebas en caché. El parche
`compatibility/numpy254-reference.patch` actualiza 40 rechazos históricos de
cuantiles a resultados válidos con NumPy 2.5.4 y conserva las aserciones
numéricas originales.

El paquete opcional de referencias contiene los 102 archivos acumulados en Lua
y sus generadores. Para ejecutar un archivo del paquete extraído con tu
compilación, sustituye la ruta de este comando:

```sh
LUA_PATH='./lua/?.lua;;' LUA_CPATH='./build/?.so;;' \
  lua5.4 /ruta/a/references/matrix192-business-day-count.lua
```

La regeneración requiere la versión NumPy fijada por cada generador. Las
pruebas históricas conservan su versión de referencia original. Cada guía
documenta las tolerancias de sus operaciones.

## Integridad de la entrega

La verificación compara todos los archivos de una extracción limpia con
`PROJECT_SHA256SUMS`, compila y repite las regresiones, los ejemplos y las
pruebas diferenciales. Los archivos publicados incluyen las sumas de los
paquetes y el informe de verificación. Los informes históricos siguen
disponibles en sus respectivas versiones.
[Entrega 0.192](https://github.com/48hoursnonstop/luaray/releases/tag/v0.192.0-dev)
· [Historial de verificación 0.173](https://github.com/48hoursnonstop/luaray/blob/v0.173.0-dev/docs/es/development/validation.md)
· [Base 0.116](https://github.com/48hoursnonstop/luaray/releases/tag/v0.116.0-dev)
