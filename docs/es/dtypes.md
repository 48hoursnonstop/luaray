---
docs_examples: true
---
# Descriptores dtype reutilizables

`lr.dtype(specification)` crea un descriptor nativo inmutable. Describe memoria
y conversión, sin contener valores de array. Sin argumento, o con nil, selecciona
float64. Un descriptor existente devuelve la misma userdata.

```lua
local lr = require("luaray")
local dtype = lr.dtype("float64")
assert(dtype.name == "float64" and dtype.kind == "f" and dtype.char == "d")
assert(dtype.itemsize == 8 and dtype.isnative and not dtype.hasobject)
assert(rawequal(lr.dtype(dtype), dtype))
assert(lr.dtype(dtype.str) == dtype)
```

## Propiedades

| Propiedad | Significado para los descriptores escalares admitidos |
| --- | --- |
| name | Nombre canónico NumPy, como float64, bytes24 o str96 |
| str | Formato de memoria, con endian, ancho y unidad temporal |
| kind, char, num | Categoría, código de carácter y número de tipo nativo |
| itemsize, alignment | Tamaño y alineación del elemento en bytes |
| byteorder | `=`, `\|`, `<` o `>`; el endian nativo se normaliza a `=` |
| flags | Flags del descriptor; Unicode incluye NEEDS_INIT (8) |
| isnative, hasobject | Orden nativo y clasificación de objetos contenidos |
| ndim, shape, base | Cero, secuencia vacía y el propio descriptor |
| fields, names, subdtype, metadata | Nil en los tipos escalares admitidos |
| isalignedstruct | Falso; aún no hay descriptores estructurados |
| descr | Secuencia nueva con nombre de campo vacío y formato de memoria |

El ancho Unicode cuenta puntos de código UCS-4: U3 ocupa 12 bytes y se llama
str96. S3 ocupa tres bytes y se llama bytes24. Estos nombres difieren de sus
formatos de memoria. Longdouble muestra el nombre NumPy de su ancho, como
float128 en la ABI comprobada; conserva la precisión real de esa ABI.

La igualdad compara equivalencia de descriptores concretos, incluidos ancho,
endian y unidad temporal. Los aliases enteros equivalentes pueden tener códigos
y números de tipo diferentes. Compara descriptores entre sí: Lua no invoca la
igualdad de userdata contra un string. `tostring(dtype)` sigue la representación
NumPy de los tipos escalares admitidos.

## Usarlos con arrays

```lua
local values = lr.array({1, 2, 3}, dtype)
local integers = lr.astype(values, lr.dtype("int32"))
assert(integers.dtype == "int32")
assert(lr.frombuffer(values, lr.dtype("uint8")).shape[1] == 24)
assert(lr.can_cast(lr.dtype("int32"), dtype))
assert(lr.dtype(lr.promote_types(lr.dtype("int8"), dtype)) == dtype)
```

El lector compartido se usa en constructores de creación/conversión/like,
`arange`, `astype`, `view`, `frombuffer`, controles dtype de matrices, uniones,
reducciones, acumulaciones y muestreo. `require` delega en la creación.
`can_cast`, `issubdtype`, `promote_types` y `result_type` admiten descriptores.
Las funciones de promoción conservan sus resultados string Lua existentes.

La propiedad `array.dtype` también conserva su string de almacenamiento Lua.
Usa `lr.dtype(array.dtype)` para inspeccionarla. Se conservan nombres como
longdouble y longlong, aunque el `name` NumPy del descriptor difiera. Otros
lectores antiguos, incluidos algunos controles de generadores aleatorios, aún
exigen strings; no se certifican descriptores en todas las APIs públicas.

## Elegir el orden de bytes

`dtype:newbyteorder(order)` devuelve un descriptor con el orden de bytes
elegido. Usa `"native"`, `"little"`, `"big"`, `"swap"` o `"ignore"`. Si
omites el orden, lo invierte. Unicode de ancho fijo admite ambos órdenes
de almacenamiento. Los arrays numéricos y temporales usan el orden nativo.

```lua
local swapped = lr.dtype("U4"):newbyteorder()
local text = lr.array({"ñ", "水"}, swapped)
local native <close> = lr.nditer(text, {
  flags = {"buffered"},
  op_flags = {"readonly", "nbo"}
})
local value = native:next()
assert(value:item() == "ñ" and lr.dtype(value.dtype).isnative)
```

## Resolver anchos sin modificar el descriptor

```lua
local unicode = lr.empty({3}, lr.dtype("U4"))
assert(unicode[1] == "" and unicode[3] == "")
local unsized = lr.dtype("S0")
local joined = lr.concatenate({lr.array({1}, "int32"), lr.array({2}, "int32")},
  {dtype = unsized, casting = "unsafe"})
assert(joined.itemsize == 11 and joined[1] == "1" and joined[2] == "2")
assert(unsized.itemsize == 0)
```

Las asignaciones Unicode respetan NEEDS_INIT, también en `empty` y `empty_like`:
los puntos de código nuevos son cero. Los valores de `empty` numérico siguen sin
inicializar. Un descriptor de ancho cero sigue siendo de ancho cero; creación,
casts, muestreo y uniones resuelven otro descriptor según su contrato.

Una unión sin ancho lo resuelve desde los descriptores de entrada, sin mirar
valores. Una única entrada Unicode de la misma clase conserva su endian;
combinar instancias normaliza mediante common-instance. El cast final del
muestreo usa el ancho de formato del dtype de cálculo.

## Aliases y errores

```lua
assert(lr.dtype("float") == lr.dtype("float64"))
assert(lr.dtype("f") == lr.dtype("float32"))
assert(lr.dtype("longlong") == lr.dtype("int64"))
assert(lr.dtype("longlong").itemsize == lr.dtype("int64").itemsize)
assert(not pcall(function() dtype.itemsize = 1 end))
```

`float` pasa a significar correctamente float64. Usa float32 o `f` para precisión
simple. Se admiten códigos numéricos de carácter/ancho y prefijos de endian
nativo. No se admiten descriptores numéricos o temporales con endian no nativo;
sí Unicode fijo con endian no nativo. Especificaciones inválidas o con NUL
incrustado fallan sin seleccionar un tipo alternativo.

La compatibilidad con NumPy 2.5.3 es parcial. No se implementan clases escalares
Python, ctypes, protocolos externos, descriptores de estructuras/subarrays/objetos/
void/StringDType, opciones align/copy/metadata del constructor, `type`, `isbuiltin`,
`newbyteorder` ni otras propiedades no listadas. Las propiedades no admitidas
fallan. Esto no implica compatibilidad completa con clases dtype ni protocolos
Python. Consulta [operaciones temporales](temporal_scaling.md) y
[verificación](development/validation.md).

La frontera nativa ofrece formato y equivalencia mediante `ln_dtype_info.h`, con
buffers de salida del llamador. Los bindings obtienen descriptores inmutables
prestados mediante `ln_lua_check_dtype`. El uso normal no requiere Python.

## Formatear un escalar de punto flotante

`lr.format_float_positional(valor, opciones)` escribe en notación decimal.
`lr.format_float_scientific(valor, opciones)` escribe en notación científica.
Un array de punto flotante de dimensión cero conserva su precisión nativa,
incluidas `float16`, `float32` y la `longdouble` de la plataforma.

```lua
local lr = require("luaray")
local valor = lr.array(math.pi, "float32")
assert(lr.format_float_positional(valor) == "3.1415927")
assert(lr.format_float_scientific(valor, { exp_digits = 4 }) == "3.1415927e+0000")
assert(lr.format_float_positional(0.125, {
    unique = false, precision = 4, sign = true,
}) == "+0.1250")
```

| Opción | Comportamiento |
| --- | --- |
| `precision` | Limita los dígitos después del punto decimal. El formato posicional con `fractional = false` limita los dígitos significativos. |
| `unique` | Vale `true` por defecto y busca la representación más corta que permite recuperar el valor, sujeta a la precisión. Con `false`, indica una precisión para redondear el valor almacenado. |
| `min_digits` | Establece un mínimo de dígitos significativos en modo único. |
| `trim` | `"k"` conserva los dígitos y el punto decimal, `"."` recorta ceros finales, `"0"` conserva un cero tras un punto sin dígitos y `"-"` recorta los ceros y el punto sin dígitos. |
| `sign` | Añade un signo positivo a los valores no negativos, cuando corresponde. |
| `pad_left`, `pad_right` | Rellenan con espacios a la izquierda o derecha del punto decimal. `pad_right` solo es posicional. |
| `exp_digits` | Rellena el exponente en notación científica. Dragon4 limita este relleno a cinco dígitos. |
| `fractional` | Solo posicional. Vale `true` por defecto. Usa `false` para contar dígitos significativos. |

Las opciones numéricas aceptan enteros de 0 a 4096. Los números y booleanos
Lua y los arrays enteros o booleanos de dimensión cero usan precisión doble.

## Inspeccionar unidades temporales y escalares

`lr.datetime_data(dtype)` devuelve la unidad temporal y su multiplicador
como dos valores Lua. Acepta un descriptor dtype o su nombre.

```lua
local lr = require("luaray")
local unidad, multiplo = lr.datetime_data(lr.dtype("datetime64[3D]"))
assert(unidad == "D" and multiplo == 3)
local generica, uno = lr.datetime_data("timedelta64")
assert(generica == "generic" and uno == 1)

assert(lr.isscalar(lr.datetime64("2025-01-01")))
assert(lr.isscalar(lr.complex(1, 2)))
assert(not lr.isscalar(lr.array(2, "int16")))
```

`lr.isscalar(valor)` reconoce números, booleanos y cadenas de Lua, además
de escalares complejos y temporales de LuaRay. Un ndarray de dimensión
cero conserva su tipo de array y cumple `a.ndim == 0`.

## Llamar a un descriptor dtype

Un descriptor dtype puede construir un array de ese tipo. Los tipos más
comunes y sus alias están en `lr.types`. Usa `lr.dtype(nombre)` cuando
necesites un ancho, un orden de bytes o una unidad temporal específicos.
Un escalar produce un array de dimensión cero. Los arrays y las secuencias
Lua se convierten con las reglas habituales de creación de arrays.

```lua
local lr = require("luaray")
local dtype = lr.types.int16
assert(dtype == lr.dtype("int16"))
assert(dtype(7):item() == 7)
assert(lr.array({1, 2}, dtype).dtype == "int16")
assert(lr.array_equal(dtype({3, 4, 5}), lr.array({3, 4, 5}, dtype)))
local fechas = lr.dtype("datetime64[D]")
assert(fechas():item().isnat)
```

Los descriptores numéricos aceptan texto decimal para conservar valores
que exceden la precisión de un número Lua. Una llamada sin argumento
produce cero, `false`, una cadena vacía o `NaT`, según el dtype. Las
constantes como `lr.int16` son cadenas válidas en las opciones de creación.

## Comprobar clases de escalares

Un dtype especifica el almacenamiento. Una clase abstracta agrupa tipos
de escalares relacionados. Usa la clase en `lr.issubdtype` o llama a su
método `accepts`.

```lua
local lr = require("luaray")
assert(lr.integer:accepts("int32"))
assert(lr.issubdtype(lr.types.float32, lr.inexact))
assert(lr.issubdtype(lr.unsignedinteger, lr.number))
assert(lr.signedinteger:accepts("timedelta64[h]"))
assert(not lr.number:accepts("bool"))
assert(lr.character:accepts("U3"))
```

| Clase | Subclases abstractas directas |
| --- | --- |
| `generic` | `number`, `flexible` |
| `number` | `integer`, `inexact` |
| `integer` | `signedinteger`, `unsignedinteger` |
| `inexact` | `floating`, `complexfloating` |
| `flexible` | `character` |

Los mismos identificadores de solo lectura están disponibles en `lr.types`.
Elige un tipo concreto como `lr.types.int32` para crear un array. Para
`issubdtype`, las duraciones pertenecen a la jerarquía de enteros con signo.
Las categorías de la Array API que usa `isdtype` excluyen las duraciones
del grupo de enteros.

Para códigos antiguos, `lr.typename("d")` devuelve `"double precision"`.
La tabla original solo cubre algunos códigos. Por ejemplo, `"e"` es un
código de dtype válido sin descripción en esa tabla. Usa `lr.dtype("d").name`
para obtener el nombre canónico. NumPy declaró obsoleta la función
`typename` en la versión 2.5.
