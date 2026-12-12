# Fuentes de referencia y licencias

NumPy 2.5.5 es la referencia de comportamiento principal. Los fixtures anteriores
generados con NumPy 2.3.5 conservan esa atribución en sus cabeceras. La
implementación importada originalmente registra el commit NumPy
`286e698f1dcf601648b165f48485ceaeec9c6231`.

Los [hashes de fuentes NumPy](https://github.com/48hoursnonstop/luaray/blob/main/compatibility/numpy-source.sha256)
identifican los archivos inspeccionados. Los generadores son herramientas de
desarrollo: el runtime Lua no ejecuta Python ni NumPy.

[NumPy 2.6.0rc1](https://github.com/numpy/numpy/releases/tag/v2.6.0rc1)
es una referencia adicional para `minmax`, `top_k` y las regresiones recientes.
Los hashes están en `compatibility/numpy-2.6.0rc1-source.sha256`. Las secuencias
de números aleatorios siguen la versión estable 2.5.5.

## Avisos de terceros

- Los componentes derivados de NumPy conservan su
  [aviso BSD](https://github.com/48hoursnonstop/luaray/blob/main/THIRD_PARTY_NUMPY_LICENSE.txt).
- PocketFFT conserva su
  [licencia](https://github.com/48hoursnonstop/luaray/blob/main/src/third_party/pocketfft/LICENSE.md).
- PCG64 y PCG64DXSM conservan el
  [aviso de PCG](https://github.com/48hoursnonstop/luaray/blob/main/src/third_party/pcg/LICENSE.txt).
- Philox4x64-10 conserva la licencia de D. E. Shaw Research en
  `src/third_party/philox/LICENSE.md`.
- BLAS/CBLAS, LAPACK y zlib son dependencias nativas externas.

Conserva estos avisos al redistribuir código o binarios. Las notas originales y
los generadores completos están en el [paquete fuente 0.116](https://github.com/48hoursnonstop/luaray/releases/tag/v0.116.0-dev).

Los checksums anteriores de 2.5.3 se conservan en
`compatibility/numpy-2.5.3-source.sha256`; los corpus históricos mantienen
la versión del intérprete que los generó.

El manifiesto de NumPy 2.5.4 se conserva en `compatibility/numpy-2.5.4-source.sha256`.
