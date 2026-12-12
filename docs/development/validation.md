# Validation

## Current source · 0.271.0-dev

This checkpoint covers singleton strides in generalized products. The new NumPy 2.5.5 fixtures passed 1,680 cases and 34,032 checks. All maintained suites and 799 Lua documentation blocks passed. ASan and UBSan passed 181 cumulative fixtures with 123 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

We tested all four generalized products with transposed batches,
broadcast inputs and empty or singleton dimensions. Of 1,680 cases with
`int16` inputs, 88 had incorrect strides in 0.270. All 1,680 now match
both NumPy 2.5.5 and 2.6.0rc1. See [singleton dimensions](../vector_products.md#singleton-dimensions).

## LuaRay 0.270.0-dev

This checkpoint covers generalized products, transfer buffers, flat iteration, scalar classes, SFC64 and Philox. The new NumPy 2.5.5 fixtures passed 6,868 cases and 174,915 checks. All maintained suites and 797 Lua documentation blocks passed. ASan and UBSan passed 180 cumulative fixtures with 123 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

### Direct comparisons

Of the 6,868 new cases, 6,866 matched each reference directly. For two
complex `vecmat` inputs, NumPy 2.5.5 and 2.6.0rc1 returned different values
when only the output layout changed. LuaRay keeps Fortran strides and uses
the values from the conjugated vector contraction, checked with `einsum`
and C-order `vecmat`. The fixture checks above include these controls.

We repeated the separate 90-ufunc sample below. With default CPU settings
4,999 of 5,007 accepted inputs matched NumPy 2.5.5 and 5,006 of 5,011 matched
2.6.0rc1. All four result tables were unchanged from 0.264, including the
runs with selected CPU features disabled.

The [inventory](../api_inventory.md) covers 675 names. LuaRay exposes 593
callables and ten abstract scalar classes. One exception maps to Lua errors
and 71 names are missing. These counts measure availability only.

## LuaRay 0.264.0-dev

All maintained tests and 781 Lua examples passed. With the CPU settings
listed below, the new NumPy 2.5.5 suite passed 1,950 cases and 24,014 checks.
ASan and UBSan reported no errors across 174 reference suites with 120
instrumented object files. Leak detection was disabled and instrumentation
covered only some linked dependencies.

### How closely do ufuncs match NumPy?

LuaRay now supports `reduce` for 25 more binary operations. Of these, 22
also gained `accumulate` and `reduceat`. See the [running balance example](../binary_math.md#reduce-values-in-order).

We tried 6,032 inputs across 90 ufuncs and ten ways to call them. The table
counts only inputs accepted by each NumPy version. Against 2.5.5 with default
CPU settings, LuaRay retained all 4,527 matches from 0.263 and added 472.
All 278 cumulative and 278 segmented cases matched. The eight differences
came from `reduce` on `arctan2` (5), `power` (2) and `ldexp` (1).

| NumPy reference | Default CPU settings | Selected CPU features disabled |
| --- | ---: | ---: |
| 2.5.5 | 4,999 / 5,007 | 5,007 / 5,007 |
| 2.6.0rc1 | 5,006 / 5,011 | 5,007 / 5,011 |

On this x86-64 host, changing only NumPy's
`NPY_DISABLE_CPU_FEATURES=X86_V4,AVX512_ICL,AVX512_SPR` changed the results.
For instance, left-to-right exponentiation of `[2.0, 3.0, 2.0, 1.0]` gives 64.
NumPy 2.5.5 returned 2 by default and 64 with those features disabled.
With 2.6.0rc1, the only reduction difference was `ldexp` under default
settings. The candidate also accepts four boolean `positive` cases that
LuaRay and 2.5.5 reject.

We checked shape, dtype and values, including signed zeros and NaNs.
Floating components used a relative tolerance of eight times the dtype's
machine epsilon. The sample measures these inputs alone.

Of 1,025 inputs excluded by 2.5.5, LuaRay raised errors for 1,003.
In the other 22, NumPy rejected the inputs to `ldexp.accumulate` and
`ldexp.reduceat`. LuaRay leaves those methods unavailable. We checked
rejection only, without comparing error classes or messages. For masked
calls we supplied an output with the first input's dtype on both sides.

The separate 1,950 cases above also test rejected inputs, masks, views and
overlapping outputs. All passed against both references with the selected
features disabled. Default settings matched 1,948 with 2.5.5 and 1,949 with
2.6.0rc1. The two test sets overlap.

We also tested forward and reversed rows of length 8,191, 8,192, 8,193,
8,194 and 16,387 to exercise the 8,192-element conversion buffer. All 440
cases matched 2.5.5 in shape, dtype and values.

## LuaRay 0.263.0-dev

This checkpoint covers integer reductions, cumulative results and segmented reductions for bitwise AND, OR, XOR, GCD and LCM. The new NumPy 2.5.5 fixtures passed 2,945 cases and 49,559 checks. All maintained suites and 777 Lua documentation blocks passed. ASan and UBSan passed 173 cumulative fixtures with 119 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

The same 2,945 cases passed with NumPy 2.6.0rc1. Tests cover transposed
and reversed views, casts, masks, empty axes, repeated indices and overlapping
outputs. See the [reduction examples](../binary_math.md#reduce-integers-along-an-axis).

## LuaRay 0.262.0-dev

This checkpoint covers fixed-width text, footer handling, Unicode whitespace and negative column selection. The new NumPy 2.5.5 fixtures passed 832 cases and 9,872 checks. All maintained suites and 773 Lua documentation blocks passed. ASan and UBSan passed 172 cumulative fixtures with 118 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

### Comparing two NumPy versions

The same 1,092 core cases passed against each version. Checks compared shape,
dtype and bytes for seven operations including axis sums and matrix products
across 13 dtypes, reversed views, transposes and empty inputs.

Against 2.6.0rc1, 777 [`minmax` and `top_k`](../along_axis.md) cases passed.
Regenerating 18 recent suites with the candidate yielded 2,892 passing cases
and 86,655 checks. The preview inventory found 588 callable names out of 677.
Cases across versions overlap.

With PCG64, seed 42 and `lam = 1e12`, LuaRay reproduced all 4,096 Poisson
samples from the stable release. The candidate matched in 1,287 positions.
Indices for tied values in `top_k` may also differ.

## LuaRay 0.259.0-dev

This checkpoint covers boolean, integer, complex and string text readers. The new NumPy 2.5.5 fixtures passed 587 cases and 7,993 checks. All maintained suites and 765 Lua documentation blocks passed. ASan and UBSan passed 169 cumulative fixtures with 117 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

## LuaRay 0.256.0-dev

This checkpoint covers PCG64DXSM and floating-point text with missing fields. The new NumPy 2.5.5 fixtures passed 302 cases and 19,051 checks. All maintained suites and 759 Lua documentation blocks passed. ASan and UBSan passed 166 cumulative fixtures with 117 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

## LuaRay 0.254.0-dev

This checkpoint covers raw PCG64 streams, exact state snapshots, jumps and seed identity. The new NumPy 2.5.5 fixtures passed 448 cases and 18,472 checks. All maintained suites and 755 Lua documentation blocks passed. ASan and UBSan passed 164 cumulative fixtures with 117 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

## LuaRay 0.250.0-dev

This checkpoint covers entropy lists, SeedSequence pools and shared child counters. The new NumPy 2.5.5 fixtures passed 222 cases and 15,712 checks. All maintained suites and 749 Lua documentation blocks passed. ASan and UBSan passed 160 cumulative fixtures with 117 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

## LuaRay 0.247.0-dev

This checkpoint covers half and divmod floating-point status and independent PCG64 children. The new NumPy 2.5.5 fixtures passed 501 cases and 15,555 checks. All maintained suites and 743 Lua documentation blocks passed. ASan and UBSan passed 157 cumulative fixtures with 117 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

## LuaRay 0.244.0-dev

This checkpoint covers scoped floating-point settings, warning handlers and ndarray operators. The new NumPy 2.5.5 fixtures passed 340 cases and 4,904 checks. All maintained suites and 741 Lua documentation blocks passed. ASan and UBSan passed 154 cumulative fixtures with 115 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

## LuaRay 0.241.0-dev

This checkpoint covers borrowed file mappings and mapped NPY loads and creation. The new NumPy 2.5.5 fixtures passed 508 cases and 16,133 checks. All maintained suites and 735 Lua documentation blocks passed. ASan and UBSan passed 151 cumulative fixtures with 114 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

## LuaRay 0.238.0-dev

This checkpoint covers typed integer ufunc options, signature queries and POSIX file-backed arrays. The new NumPy 2.5.5 fixtures passed 928 cases and 12,815 checks. All maintained suites and 731 Lua documentation blocks passed. ASan and UBSan passed 148 cumulative fixtures with 114 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

## LuaRay 0.235.0-dev

This checkpoint covers ufunc call casting, memory order, numeric output dtype and explicit signatures. The new NumPy 2.5.5 fixtures passed 1,167 cases and 14,746 checks. All maintained suites and 727 Lua documentation blocks passed. ASan and UBSan passed 145 cumulative fixtures with 112 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

## LuaRay 0.232.0-dev

This checkpoint covers greedy and exhaustive Einstein contraction planning and executed native paths. The new NumPy 2.5.5 fixtures passed 944 cases and 16,365 checks. All maintained suites and 721 Lua documentation blocks passed. ASan and UBSan passed 142 cumulative fixtures with 112 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

## LuaRay 0.230.0-dev

This checkpoint covers CPU Array API discovery and broadcast Lua callbacks. The new NumPy 2.5.5 fixtures passed 304 cases and 4,301 checks. All maintained suites and 717 Lua documentation blocks passed. ASan and UBSan passed 140 cumulative fixtures with 112 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

## LuaRay 0.228.0-dev

This checkpoint covers logical ufunc reductions, accumulation, and polynomial quotient and remainder. The new NumPy 2.5.5 fixtures passed 1,340 cases and 25,923 checks. All maintained suites and 713 Lua documentation blocks passed. ASan and UBSan passed 138 cumulative fixtures with 112 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

## LuaRay 0.226.0-dev

This checkpoint covers ordered indexed ufunc updates and numeric and temporal extrema folds. The new NumPy 2.5.5 fixtures passed 1,263 cases and 23,244 checks. All maintained suites and 709 Lua documentation blocks passed. ASan and UBSan passed 136 cumulative fixtures with 112 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

## LuaRay 0.224.0-dev

This checkpoint covers ufunc descriptors, outer products, typed reductions, and metadata-only dtype resolution. The new NumPy 2.5.5 fixtures passed 981 cases and 10,942 checks. All maintained suites and 705 Lua documentation blocks passed. ASan and UBSan passed 134 cumulative fixtures with 112 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

## LuaRay 0.222.0-dev

This checkpoint covers integer text formatting, temporal metadata, scalar classification, and callable dtype descriptors. The new NumPy 2.5.5 fixtures passed 1,511 cases and 8,230 checks. All maintained suites and 701 Lua documentation blocks passed. ASan and UBSan passed 132 cumulative fixtures with 112 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

## LuaRay 0.220.0-dev

This checkpoint covers ZIP64 directory and member metadata, bounded native Deflate input, and array archive compatibility. The new NumPy 2.5.5 fixtures passed 33 cases and 1,301 checks. All maintained suites and 695 Lua documentation blocks passed. ASan and UBSan passed 130 cumulative fixtures with 112 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

## LuaRay 0.219.0-dev

This checkpoint covers stored and Deflate-compressed NPZ archives, member checksums, and lazy array access. The new NumPy 2.5.5 fixtures passed 65 cases and 1,923 checks. All maintained suites and 695 Lua documentation blocks passed. ASan and UBSan passed 129 cumulative fixtures with 112 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

## LuaRay 0.217.0-dev

This checkpoint covers array display, scoped print options, native float and complex alignment, and array representations. The new NumPy 2.5.5 fixtures passed 1,826 cases and 2,114 checks. All maintained suites and 691 Lua documentation blocks passed. ASan and UBSan passed 127 cumulative fixtures with 111 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

## LuaRay 0.215.0-dev

This checkpoint covers text export, per-column formats, and explicit Dragon4 floating-point formatting. The new NumPy 2.5.5 fixtures passed 2,562 cases and 5,007 checks. All maintained suites and 685 Lua documentation blocks passed. ASan and UBSan passed 125 cumulative fixtures with 111 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

## LuaRay 0.213.0-dev

This checkpoint covers quoted and multiline text tables, column converters, and temporal loadtxt dtypes. The new NumPy 2.5.5 fixtures passed 870 cases and 12,321 checks. All maintained suites and 681 Lua documentation blocks passed. ASan and UBSan passed 123 cumulative fixtures with 109 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

## LuaRay 0.211.0-dev

This checkpoint covers buffered nested iteration, native-order Unicode conversion, and numeric loadtxt. The new NumPy 2.5.5 fixtures passed 1,338 cases and 172,228 checks. All maintained suites and 677 Lua documentation blocks passed. ASan and UBSan passed 121 cumulative fixtures with 109 instrumented objects. Leak detection was disabled and linked dependencies were partially instrumented.

## LuaRay 0.208.0-dev

The [ndarray iterator guide](../nditer.md) covers writable nested operands. The NumPy 2.5.5
comparison passed 588 cases and 52,581 checks. The maintained suites and
671 Lua documentation blocks passed. ASan and UBSan passed 118 cumulative
fixtures with 109 objects instrumented. Leak detection was disabled and
linked dependencies were partially instrumented.

## LuaRay 0.207.0-dev

The [ndarray iterator guide](../nditer.md) covers linked read-only nested iterators. The NumPy 2.5.5
comparison passed 436 cases and 102,580 checks. The maintained suites and
669 Lua documentation blocks passed. ASan and UBSan passed 117 cumulative
fixtures with 109 objects instrumented. Leak detection was disabled and
linked dependencies were partially instrumented.

## LuaRay 0.206.0-dev

The [ndarray iterator guide](../nditer.md) covers buffered reductions along axes. The NumPy 2.5.5
comparison passed 822 cases and 45,000 checks. The maintained suites and
667 Lua documentation blocks passed. ASan and UBSan passed 116 cumulative
fixtures with 109 objects instrumented. Leak detection was disabled and
linked dependencies were partially instrumented.

In 14 masked cases, NumPy 2.5.5 wrote a different selection from the
broadcast mask. LuaRay checked these destinations against an unmasked
NumPy control with the broadcast mask applied separately. The original
writeback traces were retained in the reference evidence.

## LuaRay 0.205.0-dev

The [ndarray iterator guide](../nditer.md) covers buffered scalar reductions. The NumPy 2.5.5
comparison passed 360 cases and 14,556 checks. The maintained suites and
665 Lua documentation blocks passed. ASan and UBSan passed 115 cumulative
fixtures with 109 objects instrumented. Leak detection was disabled and
linked dependencies were partially instrumented.

## LuaRay 0.204.0-dev

The [ndarray iterator guide](../nditer.md) covers full traversal views and logical axis projection. The NumPy 2.5.5
comparison passed 391 cases and 17,725 checks. The maintained suites and
663 Lua documentation blocks passed. ASan and UBSan passed 114 cumulative
fixtures with 109 objects instrumented. Leak detection was disabled and
linked dependencies were partially instrumented.

## LuaRay 0.203.0-dev

The [ndarray iterator guide](../nditer.md) covers mask-controlled buffered writeback. The NumPy 2.5.5
comparison passed 447 cases and 11,237 checks. The maintained suites and
661 Lua documentation blocks passed. ASan and UBSan passed 113 cumulative
fixtures with 109 objects instrumented. Leak detection was disabled and
linked dependencies were partially instrumented.

## LuaRay 0.202.0-dev

The [ndarray iterator guide](../nditer.md) covers writable streaming buffers and chunk writeback. The NumPy 2.5.5
comparison passed 594 cases and 23,950 checks. The maintained suites and
659 Lua documentation blocks passed. ASan and UBSan passed 112 cumulative
fixtures with 109 objects instrumented. Leak detection was disabled and
linked dependencies were partially instrumented.

## LuaRay 0.201.0-dev

The [ndarray iterator guide](../nditer.md) covers contiguous blocks and delayed buffer allocation. The NumPy 2.5.5
comparison passed 372 cases and 22,059 checks. The maintained suites and
657 Lua documentation blocks passed. ASan and UBSan passed 111 cumulative
fixtures with 109 objects instrumented. Leak detection was disabled and
linked dependencies were partially instrumented.

## LuaRay 0.200.0-dev

The [ndarray iterator guide](../nditer.md) covers read-only streaming buffers and ranged blocks. The NumPy 2.5.5
comparison passed 725 cases and 55,750 checks. The maintained suites and
655 Lua documentation blocks passed. ASan and UBSan passed 110 cumulative
fixtures with 109 objects instrumented. Leak detection was disabled and
linked dependencies were partially instrumented.

The 24 buffered cases with index tracking compared those indices with an
independent unbuffered traversal because NumPy 2.5.5 reported stale
coordinates or invalid flat indices. The data came from its buffered traversal.

## LuaRay 0.199.0-dev

The [ndarray iterator guide](../nditer.md) covers overlapping operands and elementwise alias exceptions. The NumPy 2.5.5
comparison passed 300 cases and 5,092 checks. The maintained suites and
653 Lua documentation blocks passed. ASan and UBSan passed 109 cumulative
fixtures with 109 objects instrumented. Leak detection was disabled and
linked dependencies were partially instrumented.

## LuaRay 0.198.0-dev

The [ndarray iterator guide](../nditer.md) covers writable temporaries and deferred writes. The NumPy 2.5.5
comparison passed 459 cases and 16,171 checks. The maintained suites and
651 Lua documentation blocks passed. ASan and UBSan passed 108 cumulative
fixtures with 109 objects instrumented. Leak detection was disabled and
linked dependencies were partially instrumented.

## LuaRay 0.197.0-dev

The [ndarray iterator guide](../nditer.md) covers read-only operand conversion, alignment and common dtypes. The NumPy 2.5.5
comparison passed 883 cases and 25,849 checks. The maintained suites and
649 Lua documentation blocks passed. ASan and UBSan passed 107 cumulative
fixtures with 108 objects instrumented. Leak detection was disabled and
linked dependencies were partially instrumented.

## LuaRay 0.196.0-dev

The [iterator range guide](../nditer.md) covers 894 range and loop-control
cases, which passed 18,760 checks. The original NumPy results differ in 270
indexed range cases. Each uses the independently executed full traversal as its
reference. Maintained suites, 161 frozen fixtures and 647 documentation blocks
passed. ASan and UBSan passed 106 cumulative fixtures with 108 instrumented
objects. Leak detection was disabled and linked dependencies were partially
instrumented.

## LuaRay 0.195.0-dev

The [ndarray iterator guide](../nditer.md) covers axis mappings and allocated
outputs. The NumPy 2.5.5 comparison passed 732 cases and 61,455 checks.
The maintained suites and 645 Lua blocks across 200 documentation pages passed.
ASan and UBSan passed with 108 instrumented objects and 105 cumulative reference
files. Leak detection was disabled and linked dependencies were partially
instrumented.

## LuaRay 0.194.0-dev

The [ndarray iterator guide](../nditer.md) describes unbuffered views and
direct writes. The NumPy 2.5.5 corpus passed 1,405 cases and 90,012 checks.
The maintained native and Lua suites passed, and all 643 Lua blocks across
200 documentation pages ran through the public module.

ASan and UBSan passed with 108 instrumented objects and 104 cumulative
reference files. Leak detection was disabled and linked dependencies received
partial instrumentation.

## LuaRay 0.193.0-dev

The [business-day offset guide](../business_day_offset.md) covers the new
calendar operation. Its differential fixture passed 579 cases and 8,670 checks
against NumPy 2.5.5. All 82 maintained native suites, 165 maintained Lua suites,
7 public Lua programs and 639 documentation blocks across 198 pages passed.

The ASan/UBSan audit passed with 105 instrumented objects and 103 cumulative
reference files. The 161 frozen differential fixtures passed in the regular build. Linked
dependencies received partial instrumentation, and leak detection was disabled.

## LuaRay 0.192.0-dev

| Check | Scope |
| --- | --- |
| Maintained regressions | 82 native suites and 164 Lua suites |
| Public examples | 7 Lua programs |
| Documentation | 635 Lua blocks across 196 English and Spanish pages |
| Frozen differential corpus | 161 fixture files, plus random and formatting references |
| Cumulative differential corpus | 102 fixture files, including 19 added since 0.173 |
| ASan and UBSan | 105 instrumented objects, maintained suites and the 102 cumulative fixtures |

The 19 new NumPy 2.5.5 fixtures compare **35,427 cases** and **2,442,877
checks**. The [release overview](../release_192.md) links each feature to
its tested contract. See the [API inventory](../api_inventory.md) for lookup
availability across 675 scoped names.

The sanitizer run instrumented 73 library units, 31 native harnesses and
the Lua runner. Linked dependencies received partial instrumentation.
Leak detection was disabled. The verification JSON records the exact scope
and a fingerprint of the executable source.

## Repeat the checks

From the source checkout, run:

```sh
make -j4 full-test
make examples
node docs/scripts/check-examples.mjs
make reference-test
```

The documentation example checker uses Node.js to extract Lua code and run it
with the compiled module. `reference-test` fetches the 0.116 archive, verifies
its SHA-256 and caches the fixtures. The checked-in
`compatibility/numpy254-reference.patch` updates 40 historical quantile
rejections to NumPy 2.5.4 success assertions and preserves the original
numeric assertions.

The release's optional reference archive contains the 102 cumulative Lua
fixtures and their generators. To run a fixture from an extracted reference
archive against your build, substitute its path below:

```sh
LUA_PATH='./lua/?.lua;;' LUA_CPATH='./build/?.so;;' \
  lua5.4 /path/to/references/matrix192-business-day-count.lua
```

Regenerating fixtures requires each generator's pinned NumPy version.
Historical fixtures retain their original version attribution. Their
operation-specific tolerances are documented in the corresponding guides.

## Release integrity

The release gate checks all files in a clean source extraction against
`PROJECT_SHA256SUMS`, rebuilds, and repeats the regressions, examples and
differential checks. The release assets include the archive checksums and the
verification report. Historical reports remain in their versioned releases.
[0.192 release](https://github.com/48hoursnonstop/luaray/releases/tag/v0.192.0-dev)
· [0.173 verification history](https://github.com/48hoursnonstop/luaray/blob/v0.173.0-dev/docs/development/validation.md)
· [0.116 baseline](https://github.com/48hoursnonstop/luaray/releases/tag/v0.116.0-dev)
