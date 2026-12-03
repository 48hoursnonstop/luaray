# Cambios en 0.208

LuaRay 0.208.0-dev reúne el trabajo desde la [0.192](release_192.md).

| Versiones | Cambios |
| --- | --- |
| 0.193 | [Desplazamientos por días hábiles](business_day_offset.md) con calendarios personalizados, reglas de ajuste y desplazamientos con signo. |
| 0.194–0.196 | [Iteración nativa sobre ndarray](nditer.md) con orden de recorrido, mapas de ejes, asignación de salidas y rangos. |
| 0.197–0.199 | Conversión de operandos, escritura diferida y protección frente a escrituras solapadas. |
| 0.200–0.203 | Lectura y escritura con buffers, bloques contiguos, inicialización diferida y máscaras. |
| 0.204–0.206 | Vistas del recorrido, proyección de ejes lógicos y reducciones por eje con buffers. |
| 0.207–0.208 | `lr.nested_iters` con cursores enlazados, vistas de escritura directa y acumuladores con broadcasting. |

Los 16 nuevos archivos de referencia de NumPy 2.5.5 abarcan 9.987 casos y
571.447 comprobaciones. Pasaron las suites mantenidas y 671 ejemplos Lua de
las guías en inglés y español. ASan y UBSan aprobaron 118 archivos de referencia
acumulados con 109 objetos instrumentados. Las [notas de verificación](development/validation.md)
describen el alcance de las pruebas y los controles independientes para las
discrepancias de NumPy en rangos, índices y máscaras.

LuaRay expone 506 de los 675 nombres incluidos en su [inventario de API](api_inventory.md).
El inventario mide disponibilidad. La cobertura de comportamiento depende
de la operación, el dtype y las opciones.
