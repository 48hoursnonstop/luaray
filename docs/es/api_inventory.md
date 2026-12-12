<script setup>
import ApiInventory from "../.vitepress/theme/ApiInventory.vue"
</script>

# Inventario de disponibilidad de API

Consulta la [referencia por tema](reference.md) para ver firmas, uso y ejemplos.

## Buscar nombres

<ApiInventory />

## Alcance y evidencia

La tabla se genera desde `compatibility/api_inventory.json`. Compara los nombres
públicos invocables de NumPy 2.5.5 con el módulo Lua compilado. Incluye los alias
y tipos de `__all__` en el módulo principal, FFT, álgebra lineal y números
aleatorios, además de métodos públicos de ndarray, Generator y ufunc.

Una coincidencia indica que puedes llamar al nombre. Consulta la
[validación](development/validation.md) para saber qué comportamientos se probaron.
El recuento excluye constantes, propiedades y variantes por tipo de dato.
Una operación puede tener otro nombre, como `lr.add_accumulate`.
LuaRay usa errores de Lua para `numpy.linalg.LinAlgError`.

Las funciones de la candidata 2.6.0rc1 se documentan por separado en
[`lr.top_k`](along_axis.md#seleccionar-los-mayores-o-menores-valores) y
[`lr.minmax`](along_axis.md#calcular-ambos-extremos).

El inventario cuenta las [clases abstractas de escalares](dtypes.md#comprobar-clases-de-escalares)
por separado. Son argumentos de solo lectura para comprobar subtipos.
Carecen de constructor y quedan fuera del recuento de funciones invocables.
