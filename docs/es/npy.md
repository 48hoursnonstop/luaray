---
docs_examples: true
---

# Guardar y cargar arrays NPY y NPZ

`lr.save(file, array)` escribe arrays individuales en el formato NPY de
NumPy. `lr.load(file)` reconoce arrays NPY y archivos NPZ por su contenido.
Un registro NPY guarda su dtype, forma, orden de memoria y bytes. Se admite
una ruta o un archivo de Lua abierto.

```lua
local lr = require("luaray")
local source = lr.asfortranarray(lr.array({{1, 2, 3}, {5, 7, 11}}, "int16"))
local file = assert(io.tmpfile())
lr.save(file, source)
assert(file:seek("set", 0) == 0)
local values = lr.load(file)
assert(lr.array_equal(source, values))
assert(values.dtype == "int16" and values.flags.f_contiguous)
assert(file:close())
```

Al guardar por ruta se agrega `.npy` si falta la extensión. La lectura
usa la ruta tal como se escribió. Un archivo abierto permanece abierto y
avanza un registro después de cada operación.

```lua
local file = assert(io.tmpfile())
lr.save(file, lr.array(7, "uint8"), {version = 2})
lr.save(file, lr.array(11, "uint8"), {version = 3})
assert(file:seek("set", 0) == 0)
assert(lr.load(file):item() == 7)
assert(lr.load(file):item() == 11)
assert(file:close())
```

La versión de salida predeterminada es 1.0. La opción `version` admite los
enteros 1, 2 o 3 para 1.0, 2.0 o 3.0. La lectura acepta las tres versiones y
comprueba el tamaño de la cabecera antes de leerla. Usa `max_header_size` para
ajustar el límite en bytes. El valor predeterminado es 10 000.

Se admiten descriptores numéricos y temporales nativos, cadenas de bytes de
ancho fijo y Unicode. Usa [archivos binarios de arrays](raw_files.md) si el
dtype y la forma se guardan por separado.

## Mapear los datos de un NPY

Pasa `mmap_mode = "r"` a `lr.load` para usar los bytes de un archivo NPY
como almacenamiento del array. Usa `"r+"` para sincronizar cambios en el
archivo y `"c"` para una copia privada. El dtype, la forma y el orden de
memoria provienen de la cabecera. Los miembros de un archivo NPZ se
siguen leyendo como arrays independientes.

```lua
local file = assert(io.tmpfile())
lr.save(file, lr.array({1, 2, 3}, "int32"))
assert(file:seek("set", 0))
local mapped = lr.load(file, {mmap_mode = "r+"})
mapped[2] = 42
mapped:flush()
assert(file:seek("set", 0))
assert(lr.load(file)[2] == 42)
assert(file:close())
```

## Crear un NPY mapeado

`lr.open_memmap(path, options)` abre un NPY existente o crea uno nuevo con
`mode = "w+"`. La creación requiere `shape` y admite `dtype`, `order`
y `version`. Escribe la cabecera en la ruta indicada y amplía el archivo
para los datos. Guarda los cambios con `:flush()`.

```lua
local path = os.tmpname()
local cleanup <close> = setmetatable({path}, {
  __close = function(file) os.remove(file[1]) end
})
local mapped = lr.open_memmap(path, {mode = "w+", shape = {2, 3}, dtype = "float32"})
mapped[2][3] = 12.5
mapped:flush()
assert(lr.open_memmap(path, {mode = "r"})[2][3] == 12.5)
```

## Guardar varios arrays en un archivo NPZ

`lr.savez(archivo, arrays)` escribe un ZIP con un miembro NPY por array.
Los campos con nombre lo conservan y los valores posicionales reciben
nombres como `arr_0` y `arr_1`. Al guardar en una ruta, se agrega `.npz`
cuando hace falta.

```lua
local lr = require("luaray")
local archivo = assert(io.tmpfile())
lr.savez(archivo, {lr.arange(4), matriz = lr.eye(2, 2)})
assert(archivo:seek("set", 0) == 0)

do
  local paquete <close> = lr.load(archivo)
  assert(#paquete == 2 and paquete.files[1] == "arr_0")
  assert(lr.array_equal(paquete.arr_0, lr.arange(4)))
  assert(lr.array_equal(paquete:get("matriz.npy"), lr.eye(2, 2)))
end
assert(archivo:close())
```

La entrada NPZ debe permitir desplazamientos. Al leer un miembro se comprueba
su CRC-32 y se devuelve un array modificable o los bytes de otro tipo de
contenido. `paquete.files` lista los nombres y `paquete:get(nombre, valor)`
lee un miembro o devuelve el valor indicado si no existe. `paquete:close()`
cierra el archivo que se abrió por ruta. Una variable `<close>` también lo
cierra al salir de su ámbito. Los archivos proporcionados por el usuario
permanecen abiertos.

`lr.savez_compressed(archivo, arrays)` escribe miembros comprimidos con
Deflate. Las dos funciones aceptan las mismas entradas. La lectura admite
miembros sin compresión o con Deflate en archivos ZIP32 y ZIP64. Al guardar,
se usa ZIP64 cuando un tamaño, un desplazamiento o el número de miembros
supera los campos ZIP32. El array y el miembro comprimido deben caber en
el espacio de memoria del proceso.

```lua
local lr = require("luaray")
local archivo = assert(io.tmpfile())
local origen = lr.zeros({128, 128}, "int16")
lr.savez_compressed(archivo, {muestras = origen})
assert(archivo:seek("end") < origen.nbytes)
assert(archivo:seek("set", 0) == 0)
local paquete <close> = lr.load(archivo)
assert(lr.array_equal(paquete.muestras, origen))
assert(paquete:close() and archivo:close())
```

## Validación

Las pruebas NPZ cubren lectura y escritura entre NumPy y LuaRay,
comprobaciones CRC-32, miembros almacenados y comprimidos, y directorios
ZIP64. Ambas implementaciones abrieron un archivo ZIP64 con 65,536 arrays
escrito por LuaRay.

Aprobaron **1 588 casos / 34 411 comprobaciones** con NumPy 2.5.5. Las pruebas leen y escriben matrices NPY 1.0, 2.0 y 3.0, preservan los órdenes C y Fortran, verifican la posición del archivo y comparan los bytes para los descriptores admitidos.
