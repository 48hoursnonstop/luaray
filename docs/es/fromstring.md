---
docs_examples: true
---
# Leer archivos de texto y cadenas

## Leer una tabla con loadtxt

`lr.loadtxt(source, options)` lee una tabla desde una ruta, un
archivo abierto, una secuencia de líneas o una función que devuelve líneas.
El dtype predeterminado es `float64`. Por defecto los espacios separan los
campos y `#` inicia un comentario. Para archivos delimitados, indica un
`delimiter` literal de un carácter. `skiprows` omite líneas físicas y
`max_rows` cuenta filas de datos. `usecols` numera las columnas desde 1 y los
negativos cuentan desde el final. Usa `ndmin = 2` para conservar las
dimensiones de filas y columnas.

```lua
local lr = require("luaray")
local table_data = lr.loadtxt({
  "# x,y",
  "1,2",
  "3,4"
}, {delimiter = ",", dtype = "int16", ndmin = 2})
assert(lr.array_equal(table_data, {{1, 2}, {3, 4}}))
```

Usa `quotechar` para admitir comentarios y delimitadores dentro de un campo
entrecomillado. Duplica la comilla para insertarla literalmente. Usa `"U"`
para inferir el ancho Unicode o indica un ancho fijo como `"U12"`. Un dtype de
bytes como `"S8"` codifica el texto conservado en Latin-1.

```lua
local lr = require("luaray")
local parts = lr.loadtxt({'A,"frame, #1"', 'B,"a""b"'}, {
  dtype = "U", delimiter = ",", quotechar = '"'
})
assert(parts:get(1, 2) == "frame, #1")
assert(parts:get(2, 2) == 'a"b')
```

Usa `converters` para transformar cada campo antes de guardarlo. Pasa una
función para todas las columnas seleccionadas o una tabla indexada por
el número de columna de origen. La función recibe el campo como texto.
Si una columna se repite en `usecols`, su convertidor se aplica a la
primera aparición.

```lua
local lr = require("luaray")
local values = lr.loadtxt({"1,missing", "2,3"}, {
  delimiter = ",",
  converters = {[2] = function(field)
    return field == "missing" and 0 or tonumber(field)
  end}
})
assert(lr.array_equal(values, {{1, 0}, {2, 3}}))

local dates = lr.loadtxt({"2021-01-01", "NaT"}, {dtype = "datetime64[D]"})
assert(tostring(dates:get(1)) == "2021-01-01")
assert(lr.isnat(dates):get(2))
```

## Leer valores faltantes con genfromtxt

`lr.genfromtxt(source, options)` acepta las mismas fuentes de texto que
`lr.loadtxt` y admite booleanos, enteros, float16, float32, float64,
complex64, complex128, cadenas Unicode y cadenas de bytes.
Los campos vacíos toman el valor `false` para booleanos, `-1` para
enteros con signo y NaN para flotantes. Usa un relleno no negativo para
los campos faltantes de tipo entero sin signo. Usa `filling_values` para
todas las columnas o una lista en el orden de las columnas elegidas.
Activa `loose = false` para exigir números o valores faltantes declarados.
`missing_values` acepta un texto separado por comas para todas las
columnas o una lista de marcadores en el orden de selección. Los
campos que se leen como números conservan su valor.

```lua
local lr = require("luaray")
local data = lr.genfromtxt({"x,y", "1,NA", ",2"}, {
  delimiter = ",", skip_header = 1, missing_values = "NA",
  filling_values = {-10, -20}, loose = false, ndmin = 2
})
assert(lr.array_equal(data, {{1, -20}, {-10, 2}}))
```

Para arrays de enteros, pasa una cadena decimal si el relleno excede el
rango del entero Lua con signo. La entrada decimal de enteros de 64 bits
conserva todos sus bits. Los booleanos aceptan `True` y `False` en
mayúsculas o minúsculas.

```lua
local lr = require("luaray")
local data = lr.genfromtxt({"1,NA", "2,3"}, {
  delimiter = ",", dtype = "uint64", filling_values = "18446744073709551615"
})
assert(data.dtype == "uint64" and data:get(2, 2) == 3)
```

Los campos complejos usan `j` en la componente imaginaria. El valor
puede ir entre paréntesis. Los campos vacíos toman NaN en la componente
real y cero en la imaginaria. Usa un número, un escalar complejo o
una cadena compleja como relleno.

```lua
local lr = require("luaray")
local data = lr.genfromtxt({"(1-2j),NA"}, {
  delimiter = ",", dtype = "complex64", filling_values = "2j"
})
assert(data:get(1).imag == -2 and data:get(2).imag == 2)
```

Usa `"U"` o `"S"` para inferir el ancho de las cadenas, o indica
un ancho como `"U12"`. Las cadenas de bytes codifican el texto UTF-8
de entrada como Latin-1. Activa `autostrip = true` para recortar el
espacio en blanco de cada campo. Un campo de texto vacío conserva
la cadena vacía.
En modo permisivo, el texto fuera de Latin-1 usa el relleno ASCII,
que por defecto vale `"???"`.

```lua
local lr = require("luaray")
local names = lr.genfromtxt({"alpha, ñ ", "beta, é "}, {
  delimiter = ",", dtype = "U", autostrip = true
})
assert(names:get(1, 2) == "ñ" and names:get(2, 2) == "é")
```

`skip_header` cuenta líneas de entrada. `max_rows` cuenta filas
aceptadas. `skip_footer` descarta los últimos registros antes de
convertirlos, sin contar líneas vacías o de comentarios. Elige entre
un `skip_footer` positivo y `max_rows` en cada lectura.
Para filas irregulares, NumPy compara el número de línea física desde la
primera fila de datos con el límite de registros. Una línea vacía o de
comentarios puede hacer que una fila irregular cuente como parte del pie
y se conserve una fila válida posterior.
`usecols` usa índices desde uno y resuelve los índices
negativos a partir de la primera fila de datos. `invalid_raise = false`
omite filas con un número de columnas incompatible y emite avisos de Lua.
El lector admite arrays homogéneos con espacios en blanco, separadores
literales o anchos fijos. Para un texto de ancho fijo, usa un entero o
una lista de anchos en `delimiter`. Los anchos se cuentan en caracteres
Unicode. Un cero en la lista produce un campo vacío.

```lua
local lr = require("luaray")
local table_data = lr.genfromtxt({"001020", "003040"}, {
  delimiter = {3, 3}, dtype = "int32"
})
assert(lr.array_equal(table_data, {{1, 20}, {3, 40}}))
```

```lua
local lr = require("luaray")
local data = lr.genfromtxt({"x,y", "1,2", "3,4", "fin de la exportación", "# nota"}, {
  delimiter = ",", skip_header = 1, skip_footer = 1
})
assert(lr.array_equal(data, {{1, 2}, {3, 4}}))
```

## Escribir una tabla con savetxt

`lr.savetxt(destination, array, options)` escribe un array de una o dos
dimensiones en una ruta o en un archivo abierto. Para un vector, escribe
un valor por línea. `fmt` admite un formato común, un formato por columna
o un formato para toda la fila. El predeterminado es `"%.18e"`. Usa
`delimiter` y `newline` para elegir los separadores, y `header` y `footer`
para añadir notas con el prefijo `comments`.

```lua
local lr = require("luaray")
local file <close> = assert(io.tmpfile())
lr.savetxt(file, {{1.25, 2}, {3.75, 4}}, {
  delimiter = ",", fmt = {"%.2f", "%d"}, header = "x,count"
})
assert(file:seek("set"))
local samples = lr.loadtxt(file, {delimiter = ",", ndmin = 2})
assert(lr.array_equal(samples, {{1.25, 2}, {3.75, 4}}))
```

## Leer una cadena con fromstring

Usa `lr.fromstring(texto, {sep = ",", dtype = "float64"})` para leer valores
delimitados en un array propio unidimensional. El separador es obligatorio.
El dtype predeterminado es float64.

```lua
local lr = require("luaray")
local values = lr.fromstring("1, 2, -3", {sep = ",", dtype = "int16"})
assert(values[1] == 1 and values[3] == -3)
assert(values.flags.owndata)
```

Un separador puede contener varios caracteres. Los espacios del separador
coinciden con secuencias de espacios ASCII. Un separador compuesto solo por
espacios permite leer valores separados por cualquier espacio ASCII.

```lua
local xy = lr.fromstring("3.5\t -2.0", {sep = " "})
assert(xy[1] == 3.5 and xy[2] == -2)
local pair = lr.fromstring("1 :: 2", {sep = "::"})
assert(pair.size == 2)
```

Usa `count` para leer un prefijo. Un count negativo lee hasta el final. Cero
devuelve un array vacío. Un count positivo exige esa cantidad de valores.
Así se evitan los elementos sin inicializar que NumPy 2.5.5 puede devolver
cuando el texto termina antes.

```lua
local prefix = lr.fromstring("1,2,skip", {sep = ",", count = 2})
assert(prefix.size == 2 and prefix[2] == 2)
assert(not pcall(lr.fromstring, "1", {sep = ",", count = 2}))
```

Se admiten enteros, booleanos, flotantes reales, complex64, complex128 y ticks
enteros para dtypes temporales. El texto entero sigue las reglas de conversión
del lector nativo. Las cadenas de ancho fijo y clongdouble carecen de un
lector en el origen. Para datos binarios, usa `frombuffer`.

La lectura de texto aprobó **8 848 casos / 50 732 comprobaciones** con NumPy 2.5.5. Incluye 60 casos de seguridad con un count mayor que el número de valores disponibles. LuaRay rechaza esas solicitudes. Los demás casos cubren valores, dtype, forma, separadores, desbordamiento, precisión extendida, componentes complejos, entradas grandes y texto inválido. También pasaron las regresiones en Lua y C.
