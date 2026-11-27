---
docs_examples: true
---

# Desplazar fechas por días hábiles

Usa `lr.busday_offset(dates, offsets, options)` para adelantar o retroceder fechas
en un calendario de días hábiles. La función primero ajusta cada fecha con la
regla `roll`. Después la desplaza la cantidad indicada de días hábiles.
Un desplazamiento de cero aplica únicamente el ajuste.

```lua
local lr = require("luaray")
local friday = lr.busday_offset("2021-07-31", 0, {roll = "modifiedfollowing"})
assert(tostring(friday) == "2021-07-30")

local calendar = lr.busdaycalendar {holidays = {"2026-11-23"}}
local next_day = lr.busday_offset("2026-11-20", 1, {calendar = calendar})
assert(tostring(next_day) == "2026-11-24")
```

## Ajustar una fecha inhábil

| `roll` | Resultado |
| --- | --- |
| `"raise"` (predeterminado) | Produce un error de Lua para una fecha inhábil o NaT. |
| `"nat"` | Devuelve NaT para una fecha inhábil o NaT. |
| `"following"`, `"forward"` | Ajusta al siguiente día hábil. |
| `"preceding"`, `"backward"` | Ajusta al día hábil anterior. |
| `"modifiedfollowing"` | Intenta avanzar. Si cambia el mes, retrocede. |
| `"modifiedpreceding"` | Intenta retroceder. Si cambia el mes, avanza. |

Con cualquier regla salvo `"raise"`, NaT se conserva. Pasa un calendario mediante
`options.calendar` o indica `weekmask` y `holidays` directamente. El calendario
predeterminado incluye de lunes a viernes. La guía de
[calendarios de días hábiles](business_days.md) explica el formato de la máscara
y la normalización de festivos.

## Combinar fechas y desplazamientos

Se admiten cadenas de fecha y arrays que se puedan convertir con seguridad a
`datetime64[D]`. Los desplazamientos admiten números y booleanos Lua, cadenas
con enteros decimales, secuencias anidadas y arrays que se puedan convertir con
seguridad a `int64`. Un número Lua fraccionario se trunca hacia cero. La
conversión segura rechaza un array de punto flotante.

```lua
local dates = lr.array({{"1970-01-01"}, {"1970-01-06"}}, "datetime64[D]")
local result = lr.busday_offset(dates, {-1, 0, 1})
assert(lr.array_equal(result:astype("int64"), {{-1, 0, 1}, {4, 5, 6}}))
```

Una consulta escalar devuelve un escalar de fecha de LuaRay. Una consulta
de arrays devuelve un array `datetime64[D]`. Pasa un array `out` escribible
con dtype y forma compatibles para reutilizarlo. El cálculo termina antes de
copiar el resultado a `out`. Un ajuste fallido o una fecha que supera el rango
representable producen un error. Usa el [conteo de días hábiles](business_day_count.md)
para medir un intervalo.

## Validación

Aprobaron 579 casos y 8 670 comprobaciones con NumPy 2.5.5. Incluyen todas
las reglas de ajuste, cambios de mes, festivos, NaT, desplazamientos con signo,
broadcasting, dtypes y disposición de la salida. Las pruebas nativas también
cubren los límites de los enteros de 64 bits con signo.
