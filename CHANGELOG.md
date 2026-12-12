# Changelog

## 0.271.0-dev

- Correct singleton strides for Fortran and automatic output order in matmul, matvec, vecmat and vecdot. Preserve the layout of explicit output arrays.

## 0.270.0-dev

- Add `lr.random.Philox` with 256-bit counters, direct keys, block jumps, seed spawning and buffered state restoration.

## 0.269.0-dev

- Add `random.SFC64` with reproducible raw words, cached 32-bit draws, generator distributions and child streams.

## 0.268.0-dev

- Provide ten read-only abstract scalar classes for subtype checks and the legacy `typename` code lookup. Track the class tokens separately from callable APIs.

## 0.267.0-dev

- Add `array.flat`, `lr.flatiter` and `lr.iterable`. Read and write scalar positions, slices, integer arrays and masks on strided views.

## 0.266.0-dev

- Add `getbufsize` and `setbufsize` for buffered ufuncs and converted reductions. Restore capacity on exit from `errstate` and keep segmented reductions independent of transfer chunking.

## 0.265.0-dev

- Add generalized ufunc descriptors for matrix and vector products, core axis mapping, computation dtypes, casting and output order. Support extra output batch axes for matrix multiplication.

## 0.264.0-dev

- Extend `reduce` to 25 binary ufuncs and `accumulate` and `reduceat` to 22.
  Preserve operand order, identities, masks and integer exponents for `ldexp`.

## 0.263.0-dev

- Add `reduce`, `accumulate` and `reduceat` for `bitwise_and`, `bitwise_or`,
  `bitwise_xor`, `gcd` and `lcm`. Keep integer widths and stage overlapping writes.
- Replace the native module and test binaries only after a successful link.
- Remove four C11 build warnings in formatting, sampling, quantiles and matrix operations.

## 0.262.0-dev

- Add `minmax` and `top_k` based on NumPy 2.6.0rc1. Compute both
  extrema in one native traversal and return one-based selection indices.
- Match NumPy's handling of Unicode whitespace, negative column indices
  and malformed rows near a footer in `genfromtxt`.
- Check the Lua runtime before loading the native module to prevent crashes
  when the system interpreter uses an incompatible ABI.
- Derive the bilingual API summary from the runtime inventory.

## 0.261.0-dev

- Support `skip_footer` when reading tabular text.

## 0.260.0-dev

- Read fixed and variable column widths in Unicode characters.

## 0.259.0-dev

- Read Unicode and Latin-1 fields with optional whitespace trimming.

## 0.258.0-dev

- Read complex fields, including imaginary coefficients and scientific notation.

## 0.257.0-dev

- Read booleans and integers, including exact 64-bit decimal fields.

## 0.256.0-dev

- Add `genfromtxt` for floating-point text with missing fields.

## 0.255.0-dev

- Add PCG64DXSM streams, checkpoints, jumps and independent children.

## 0.254.0-dev

- Expose the SeedSequence associated with a PCG64 stream. Preserve the
  original entropy and child position when exposing an existing stream.

## 0.253.0-dev

- Add `PCG64:jumped()` to produce a new stream advanced by the standard
  PCG64 jump distance. Support signed and 128-bit hexadecimal jump counts.

## 0.252.0-dev

- Read and restore the exact PCG64 state, including its cached uint32.
  Advance by signed Lua integers and hexadecimal offsets up to 128 bits.

## 0.251.0-dev

- Expose PCG64 and Generator constructors that share a native stream.
  Add exact uint64 raw draws and optional discard without consuming
  the cached uint32 sample.

## 0.250.0-dev

- Seed PCG64 generators from SeedSequence objects and share the child
  counter between generators using the same sequence. Reuse existing
  generators passed to `default_rng`.

## 0.249.0-dev

- Expose NumPy-compatible SeedSequence pools, uint32 and uint64
  state generation, and hierarchical spawning with explicit keys.

## 0.248.0-dev

- Accept lists of nonnegative seed integers in `default_rng` and
  `Generator:reseed`. Normalize their words using NumPy’s SeedSequence
  rules and retain the entropy for nested spawning.

## 0.247.0-dev

- Spawn independent PCG64 generators with NumPy-compatible SeedSequence
  keys. Child counters, nested streams and reseeding preserve reproducible
  generator identities without advancing the parent draw stream.

## 0.246.0-dev

- Apply floating-point policies to `fmod` and both results of `divmod`.
  Report integral zero divisors and preserve both supplied outputs on a
  reported arithmetic exception.

## 0.245.0-dev

- Propagate float16 conversion overflow and underflow through elementwise
  error policies, including exact subnormal and ties-to-even boundaries.

## 0.244.0-dev

- Apply floating-point error policies to ndarray arithmetic operators.
  Report integer division by zero and signed minimum divided by minus
  one while preserving wrapped result values.

## 0.243.0-dev

- Deliver floating-point conditions to coroutine-local callbacks and
  log writers. Add printing to the standard error stream and restore handlers when leaving scoped error settings.

## 0.242.0-dev

- Handle real floating-point divide, overflow, underflow and invalid
  statuses in native elementwise arithmetic. Add coroutine-local policies
  and scoped settings. Evaluate only active elements of ufunc masks.

## 0.241.0-dev

- Add `open_memmap` to create and reopen mapped NPY arrays. Write the NPY
  header directly and extend the file without allocating an owned payload.

## 0.240.0-dev

- Load NPY contents as native mappings with `mmap_mode`. Preserve shape,
  dtype and Fortran storage, and validate that the payload exists before
  a mapped load.

## 0.239.0-dev

- Map open Lua file handles while keeping the stream position and ownership.
  Synchronize pending stdio writes before mapping and keep views valid when
  callers close the original handle.

## 0.238.0-dev

- Map raw numeric or fixed-width array data from regular files with POSIX
  mmap. Share mappings through ndarray views, synchronize writable shared
  pages, and support readonly and private copy-on-write modes.

## 0.237.0-dev

- Resolve complete and partial numeric ufunc signatures without computing
  arrays. Respect output dtype constraints and the input promotion rules
  for mixed-output operations.

## 0.236.0-dev

- Apply the shared ufunc signature, dtype, casting and layout controls to
  invert, bitwise_count, shifts, gcd and lcm.

## 0.235.0-dev

- Select numeric elementwise ufunc signatures with compact dtype codes
  or a list of input and output descriptors. Partial signatures keep
  default promotion for unspecified slots.

## 0.234.0-dev

- Select native numeric elementwise loops with the `dtype` call option.
  Apply masking, casting, output layout and output writeback to the loop
  chosen for that calculation.

## 0.233.0-dev

- Apply explicit input and output casting rules for native elementwise
  ufuncs. Add C, Fortran, automatic and keep-order execution and allocation
  for unary, binary and multi-output kernels.

## 0.232.0-dev

- Execute planned Einstein contractions through the native strided engine.
  Planned elementwise pairs preserve the sign of zero and planned pairs
  validate casting from the calculation dtype into their output.

## 0.231.0-dev

- Plan tensor contractions with `einsum_path`, including greedy or exhaustive
  search, intermediate element budgets, one-based step lists and numeric costs.

## 0.230.0-dev

- Add vectorized Lua callbacks with array broadcasting, explicit output dtypes,
  multiple returns and positional exclusions.

## 0.229.0-dev

Adds CPU device inspection, ndarray device identity, and Array API
namespace capability and dtype queries.

## 0.228.0-dev

Adds polynomial long division with typed quotient and remainder arrays
and descending-power coefficient order.

## 0.227.0-dev

Adds reductions, accumulation, and segmented reductions for logical ufuncs.
Logical reductions support initial truth values, boolean masks, and supplied
output arrays.

## 0.226.0-dev

Adds cumulative and segmented minima and maxima for numeric and temporal
arrays, including the NaN-skipping `fmin` and `fmax` variants.

## 0.225.0-dev

Adds `ufunc:at` with sequential updates at repeated indices, broadcasting
on indexed views, and snapshots for overlapping input arrays.

## 0.224.0-dev

Adds ufunc dtype resolution before execution, with strong descriptors,
weak Lua scalar kinds, casting rules, and output dtype constraints.

## 0.223.0-dev

Adds callable ufunc descriptors with native loop metadata and outer
products. Common reductions, accumulation, and segmented reductions
reuse the typed native array engine.

## 0.222.0-dev

Makes dtype descriptors callable and exposes named numeric and string
descriptors under `lr.types`. Calls convert a scalar or array to the
selected dtype and preserve exact integer and extended floating-point input.

## 0.221.0-dev

Adds binary and base-2–36 integer representations, scalar classification,
and temporal dtype unit and multiplier inspection.

## 0.220.0-dev

Reads and writes ZIP64 directory records and extended member sizes and
offsets. Deflate transfers split input into bounded native chunks.

## 0.219.0-dev

Adds `savez_compressed`, Deflate member decoding, and native CRC-32 through
zlib. Archives can mix stored and compressed members.

## 0.218.0-dev

Adds `savez` and lazy `load` for stored NPZ archives with named arrays,
checksum validation, and explicit archive lifetime management.

## 0.217.0-dev

Adds `array_str` and `array_repr` and extends array display to floating-point
and complex dtypes. Float formatting preserves native precision, aligns
decimal points, and supports scientific notation and nonfinite labels.

## 0.216.0-dev

Adds `array2string` with multidimensional summaries and line wrapping for
integer, boolean, string, and temporal arrays. Print options support
coroutine-local defaults and scoped callbacks.

## 0.215.0-dev

Exposes the native Dragon4 positional and scientific float formatters with
precision, rounding, sign, trimming, padding, and exponent controls.

## 0.214.0-dev

Adds `lr.savetxt` with formats for rows and columns, exact unsigned integer
output, complex values, and optional headers and footers.

## 0.213.0-dev

Adds field converters and datetime and timedelta dtypes to `loadtxt`.

## 0.212.0-dev

Adds quoted and multiline fields to `loadtxt`, with fixed-width Unicode
and Latin-1 byte strings.

## 0.211.0-dev

Adds `lr.loadtxt` for numeric tables, with column selection, custom
delimiters and comments, and bounded reading from files or Lua iterators.

## 0.210.0-dev

Adds `dtype:newbyteorder()` for supported descriptor orders and `nbo` for
native-order iterator views, including Unicode buffering and writeback.

## 0.209.0-dev

Adds buffering to the innermost nested iterator, including dtype
conversion and writeback when an outer iterator moves. A failed
conversion preserves the linked cursor positions for retry.

## 0.208.0-dev

Adds readwrite and writeonly operands to nested iterators with direct
write-through and broadcast accumulator support.

See the [release overview](docs/release_208.md) for the work since 0.192.

## 0.207.0-dev

Adds linked read-only nested iterators over logical axis groups. Each
inner iterator follows its parent's cursor while returned views retain
their original locations.

## 0.206.0-dev

Adds buffered reductions along axes, groups compatible accumulator blocks,
and retains their working dtype across consecutive blocks. Masked
reductions select each accumulator using its broadcast mask value.

## 0.205.0-dev

Adds buffered reductions into one writable cell, with zero-stride views,
dtype conversion between chunks, and broadcast mask support.

## 0.204.0-dev

Adds traversal-order views for unbuffered iterators, and logical axis
projection for iterators with multi-index tracking.

## 0.203.0-dev

Adds `arraymask` and `writemasked` for buffered writeback. Boolean and
unsigned byte masks select cells during validation and writeback.

## 0.202.0-dev

Adds writable streaming buffers with chunk-level writeback, readwrite and
writeonly operands, and cast validation before committing a chunk. Direct
writes remain available when the operand layout fits the iterator.

## 0.201.0-dev

Adds contiguous operand blocks and delayed buffer allocation. A reset
loads the first buffered values, and an iterator can report whether that
allocation is pending.

## 0.200.0-dev

Adds read-only buffered iteration with chunked dtype conversion, configurable
buffer sizes, and ranged external loops. Direct views retain their strides
when the layout permits. Materialized views keep their data after iteration.

## 0.199.0-dev

Adds `copy_if_overlap` to protect reads from overlapping writes. Identical
elementwise aliases can bypass a copy when both operands opt in. Disjoint
strided views avoid a temporary when their byte offsets prove separation.

## 0.198.0-dev

Adds `updateifcopy` for writable iterator conversions. Originals are locked
during traversal and written back on close. Iterator copies share one
writeback, and a failed conversion leaves the original arrays intact.

## 0.197.0-dev

Adds read-only `nditer` conversion through native dtype transfers, aligned
temporary arrays, descriptor inference for unsized text, and common dtypes.
Copied operands use the iterator layout and preserve logical traversal.

## 0.196.0-dev

Adds bounded `nditer` ranges with one-based half-open endpoints. Iterators
can stop tracking coordinates and switch to strided blocks at runtime.
Range checks bound every seek and advance.

## 0.195.0-dev

Adds explicit `nditer` axis maps and shape constraints. Iteration can allocate
native output arrays in traversal order, project or permute operands, broadcast
additional dimensions, and perform reductions into allocated outputs.

## 0.194.0-dev

Adds unbuffered `lr.nditer` with typed scalar views, strided external blocks,
broadcasting, C/F/A/K traversal, index tracking, and direct writes or reductions
into arrays. Iterator views retain their storage and enforce read permissions.

## 0.193.0-dev

Adds `lr.busday_offset` with signed offsets, all six business-day roll rules and
the two direction aliases, custom holiday calendars, broadcasting, and writable
output views. Generic datetime construction accepts all-NaT text arrays.

## 0.192.0-dev

- Standardized Lua documentation examples and API references on the `lr` alias.

- Published a searchable documentation website with topic navigation, page outlines,
  English/Spanish switching, mobile navigation, and light/dark appearance.
- Added getting-started and array fundamentals guides with executable Lua examples.

- Reduced the main source tree to the library, subject-based examples, maintained
  tests, and current English/Spanish documentation.
- Moved generated oracle data and development generators out of the main tree.
  `make reference-test` checks the current engine against the verified 0.116 corpus.
- Simplified the build and CI without changing numerical kernels or the release version.

### 0.192 changes

- Count signed business-day intervals with broadcast date ranges, sorted holidays,
  and overflow-checked spans.
- Add a bilingual reference index and searchable API inventory, introductory FFT,
  linear algebra, and random guides, and 59 additional checked Lua code blocks.

This release includes the development milestones from 0.174 through 0.191 below.
See the [bilingual release overview](https://48hoursnonstop.github.io/luaray/release_192)
for guide links and reference counts.

## 0.191.0-dev

Adds immutable business-day calendars and vectorized day queries with normalized holidays, weekmasks and bilingual guides.

## 0.190.0-dev

Adds lazy broadcast iteration and indexed enumeration with one-based coordinate tables and bilingual examples.

## 0.189.0-dev

Adds LAPACK-backed polynomial least-squares fitting with weights, rank diagnostics and coefficient covariance. Adds bilingual guides.

## 0.188.0-dev

Adds monic and characteristic polynomial coefficients, LAPACK-backed polynomial roots and legacy type code selection. Adds bilingual guides.

## 0.187.0-dev

Adds polynomial coefficient arithmetic, differentiation and integration, and Horner evaluation. Adds English and Spanish guides.

## 0.186.0-dev

Adds nonfinite replacements, piecewise functions and numeric aliases with bilingual examples.

## 0.185.0-dev

Fixes sort, argsort and selection for temporal and fixed-width text dtypes. Adds sort_complex and bilingual ordering guides.

## 0.184.0-dev

Adds nested block assembly and zero-boundary trimming with one-based axes and bilingual guides.

## 0.183.0-dev

Adds direct native Einstein summation with strided operands, ellipses, repeated labels, typed contractions and writable output arrays. Adds bilingual guides.

## 0.182.0-dev

Adds per-axis array padding with constant, edge, wrap, reflection, ramp, statistical, empty and callback modes. Adds English and Spanish guides.

## 0.181.0-dev

Adds Bartlett, Blackman, Hamming, Hann and Kaiser windows, modified Bessel I0 and normalized sinc with bilingual guides.

## 0.180.0-dev

Adds two-dimensional and multidimensional histograms with typed edge vectors, weighted counts, density normalization and bilingual guides.

## 0.179.0-dev

Adds covariance and Pearson correlation, including frequency and amplitude weights, complex data and bilingual guides.

## 0.178.0-dev

Adds one-dimensional convolution and conjugating cross-correlation, with default, full, same and valid modes. Adds English and Spanish guides.

## 0.177.0-dev

Adds histogram counts and densities with uniform and explicit bins, typed
weights and English and Spanish guides.

## 0.176.0-dev

Adds `histogram_bin_edges` for fixed counts, explicit boundaries and the eight
NumPy width estimators. Adds English and Spanish guides.

## 0.175.0-dev

Adds `digitize` for increasing and decreasing intervals. Native
`searchsorted` now handles fixed-width text and temporal descriptors and
matches the NumPy 2.5.5 pivot schedules. Adds English and Spanish guides.

## 0.174.0-dev

Adds `save` and `load` for typed NPY files and open Lua streams. Supports
NPY versions 1.0 to 3.0, C and Fortran storage, and bounded header parsing.
Adds English and Spanish guides.

## 0.173.0-dev

Adds `union1d`, `intersect1d`, `setdiff1d`, and `setxor1d`. Intersections
can return the first original positions in both input arrays. Adds English
and Spanish guides.

## 0.172.0-dev

Adds `isin` with exact signed and unsigned integer lookup, direct comparison,
stable sort, and inverted masks. Adds English and Spanish guides.

## 0.171.0-dev

Adds `unique`, `unique_all`, `unique_counts`, `unique_inverse` and
`unique_values`. Includes distinct slices, first indices, inverse maps,
counts and dtype-specific handling of missing values.

## 0.170.0-dev

Adds `lexsort` with stable multi-key order over numeric, fixed text and
temporal arrays. Returns one-based indices for every slice along an axis.
Adds English and Spanish guides.

## 0.169.0-dev

Adds `matvec`, `vecmat`, `vecdot` and `vdot`, with complex conjugation,
batch broadcasting and typed output views. `linalg.vecdot` now contracts
vectors directly, including rank-64 inputs. Adds English and Spanish guides.

## 0.168.0-dev

Adds `concat`, `permute_dims`, `matrix_transpose` and `unstack`. Array joins
reserve Lua stack space for their retained inputs and temporary views. Adds
English and Spanish layout guides.

## 0.167.0-dev

Adds the real ufuncs `nextafter`, `spacing`, `heaviside`, `logaddexp` and
`logaddexp2`. Includes binary16 bit-level stepping and dtype-specific spacing.
Adds English and Spanish guides.

## 0.166.0-dev

Adds `cumulative_sum` and `cumulative_prod` with an optional initial identity,
typed accumulators and output views. Accumulation now validates the existing
contents of text destinations when the loop uses a numeric dtype. Adds English
and Spanish guides.

## 0.165.0-dev

Adds binary `fromfile` and `ndarray:tofile` for paths and open Lua file handles.
Reads support item count and relative byte offsets. Writes preserve element
bytes in logical C order for strided arrays. Adds English and Spanish guides.

## 0.164.0-dev

Adds `fromstring` for separated numeric text, with explicit dtype and count,
NumPy-compatible whitespace and delimiter handling, and a bounded native
parser. The reader raises an error when a fixed count exceeds the available
items. Adds English and Spanish guides with executable examples.

## 0.163.0-dev

Updates the primary reference to NumPy 2.5.5. All-NaN slices follow quantile dtype
promotion. Complex square root rescales both components for huge operands.
Take in wrap mode returns an empty result when its selected axis and result
are both empty. Eight historical nanquantile dtype expectations are updated.

Adds `isposinf` and `isneginf` for real arrays, with broadcastable typed output
buffers and alias-safe mask evaluation. Adds English and Spanish examples.

## 0.162.0-dev

Corrected strict packing of ordinary integers into clongdouble to use the
source's double-component scalar conversion. The shared native packing kernel
now applies the rule consistently to construction, full/fill, assignment,
copyto, fromiter and weak ufunc operands. Typed rank-zero arrays and real
longdouble retain raw native precision. Removed the separate fromiter workaround.

Validated 3,080 NumPy 2.5.4 cases /55,356 exact checks, 61 permanent Lua checks,
a native packing/raw-casting harness and C++ header/link execution. English and
Spanish creation guides include an executed wide-integer example. Significant
x87 bytes are checked and padding is omitted; other ABIs remain uncertified.

## 0.161.0-dev

Added native isdtype scalar-class/category selection and common_type inexact
precision selection. Dense Lua selector sequences validate every element,
including entries after a match. Class matching ignores string widths and time
units but distinguishes equal-width scalar classes. Common type returns a dtype
descriptor, selects at least float64 for integer/duration inputs, and examines
metadata without reading array values.

Validated 5,468 NumPy 2.5.4 cases /18,625 checks, 39 permanent Lua checks,
a native classification/precision harness and C++ header/link execution.
Added executable EN/ES guides. Python scalar class returns adapt to Lua dtype
descriptors; foreign/object/structured/StringDType and all ABI behavior remain
uncertified.

## 0.160.0-dev

Added native finfo/iinfo records using host format constants and checked integer
endpoints. Complex formats resolve to their real component and share the finfo
cache. Records are immutable Lua userdata; longdouble fields and the uint64
maximum return independent typed rank-zero arrays to preserve precision/range.
Dtype descriptors and ordinary Lua scalar inference are supported.

Validated 260 NumPy 2.5.4 cases /2,849 checks, 62 permanent Lua checks,
a native limits harness and C++ header/link execution. Added executable EN/ES
guides. Lua scalar return types, record immutability and short representations
are explicit adaptations; all Python class/mutation/formatting and host ABI
behavior remains uncertified.

## 0.159.0-dev

Added native fromiter with checked geometric buffer growth, count-limited or
end-of-stream consumption, direct scalar packing and original Lua callback
error propagation. Typed rank-zero values retain native precision and casting;
ordinary values retain strict scalar bounds. Accepts callable Lua objects and
coroutine.wrap producers; buffers remain rooted during callbacks and GC.

Validated 11,367 NumPy 2.5.4 cases /153,738 checks, 58 permanent Lua checks,
a native allocation/overflow harness and C++ header/link execution. New English
and Spanish guides execute their examples. Python object/length-hint protocols,
like dispatch, structured/subarray dtypes and higher-rank elements remain
unsupported. Counts are strict Lua integers and nil marks end of stream.

## 0.158.0-dev

Updated the primary behavioral reference to NumPy 2.5.4. Preserves historical
source pins and oracle attribution. Empty retained axes and empty axis tuples
now work in ordinary quantiles/medians, keepdims results have retained views
with zero reduced-axis strides, medians preserve the source's K layout, and
fraction-vector promotion preserves longdouble. Condition-number min/max norms
now propagate inverse NaNs correctly; temporal accumulation validates output
classes even for empty inputs.

Validated 61,332 new focused cases / 617,872 checks against NumPy 2.5.4 plus
2,700 regenerated historical quantile cases. Added 130 permanent Lua checks,
a native harness, C++ header/link execution and executable EN/ES quantile guides.
The immutable 0.116 reference archive remains unchanged; 40 explicit former
rejections are updated to stronger source-defined success assertions after
extraction. Every original numeric assertion is preserved. The NumPy empty-axis
unpackbits defect was also reproduced with the actual 2.5.4 interpreter.

## 0.157.0-dev

Added native packbits/unpackbits with big/little bit order, zero padding,
C flattening or explicit axes, signed/noncanonical Boolean truth values,
unpack count trimming/extension and independent uint8 results. Handles
C/F, reversed, stepped, broadcast, read-only and unaligned inputs. Preserves
the pinned source's explicit-axis rank limit and legacy bitorder parsing.

Validated 37,640 NumPy 2.5.3 cases / 250,644 checks, 201 permanent Lua checks,
a native harness and C++ header/link execution. The corpus regenerates exactly.
Another 358 undefined source-output cases are excluded: expanding an empty
packed axis to a positive count uses defined zeros in LuaRay, rather than
NumPy 2.5.3's uninitialized output. Added executable English/Spanish guides.

## 0.156.0-dev

Added native bincount for zero-origin category data, independent writable output,
optional float64 weights and minimum lengths. Includes sequential accumulation,
integer/Boolean coercion, strided/read-only/unaligned inputs, checked output size
and NumPy's empty-input weight bypass. Lua bindings offer positional arguments
or a strict weights/minlength options table.

Validated 6,937 NumPy 2.5.3 cases / 50,126 checks, 93 permanent Lua checks,
a native harness and C++ header/link execution. The corpus regenerates exactly;
48 oversized/source-overflow cases are excluded. Added executable English/Spanish
guides, including zero-origin labels versus one-based result indexing.

## 0.155.0-dev

Added native ravel_multi_index and unravel_index, using one-based Lua locations,
C/F logical order, broadcasting and per-axis raise/wrap/clip modes. Scalar inputs
return Lua integers; array coordinates are writable views of owned interleaved
storage. Added shared KEEPORDER axis planning without increasing ufunc operands.
Corrected six defensive multiplication-overflow checks in take/indexing to use
the helper's Boolean failure result.

Validated 40,822 NumPy 2.5.3 cases / 391,028 checks, 168 permanent Lua checks,
a native harness and C++ header/link execution. The corpus regenerates exactly.
Location rebasing, scalar representation and narrow/Boolean operand upcasts are
explicit adaptations. Another 1,472 unrepresentable-location cases and unsafe
upstream inputs were excluded. Added executable English/Spanish documentation.

## 0.154.0-dev

Added native invert/bitwise_count/left_shift/right_shift/gcd/lcm ArrayMethods,
four public aliases and Lua ~ / << / >> operators. Includes signed-magnitude
counts, checked shifts, arithmetic sign extension, fixed-width wrapping,
broadcasting, output masks and default-versus-uniform alias resolution.
Fixed noncanonical Boolean-to-numeric conversion and symmetric numeric alias
promotion. New integer functions reject unsupported option-table keys.

Validated 144,844 NumPy 2.5.3 cases / 3,318,010 checks, 6,242 new permanent Lua
checks, a native harness and C++ header/link execution. Both corpora regenerate
exactly; all 256 Boolean payloads are included. Scalar ufunc returns explicitly
follow LuaRay's typed rank-zero convention. Added executable English/Spanish guides.

Corrected the private sanitizer driver to derive rebuilds from its declared
harness list and verify ASan symbols in every listed object. The 0.153 release
received a published correction and a successful repeat audit of its unchanged
source; its initial report overstated the instrumented harness count by one.

## 0.153.0-dev

Added apply_over_axes with ordered/repeated axis callbacks, shared intermediate
state, singleton restoration, scalar-result coercion and preserved callback errors.
Fixed squeeze identity when no axes are removed and scalar reduction axis-table
validation. Implemented zero-width fixed-string sum, descriptor/out resolution,
initialized zero-stride results, masks and typed seeds including Boolean provenance.
Disjoint numeric outputs preserve committed seeds after string conversion errors.

Validated 193,600 NumPy 2.5.3 cases / 4,923,021 checks and 443 new Lua checks plus
a native harness and C++ header/link smoke. Scalar callback representations and
string returns are explicitly normalized to Lua conventions; 180 fresh reference
process groups avoid observed NumPy dtype/output dispatch-cache history. Added
executable English/Spanish guides. Full scalar-class and overlap failure-writeback
compatibility remains uncertified.

## 0.152.0-dev

Added apply_along_axis with shared one-dimensional callback views, C-order
invocation, first-result dtype/shape allocation, result-axis insertion and
broadcast assignment. Supports trailing Lua parameters including nil, callable
objects, read-only inputs and unchanged callback errors with prior writes retained.

Validated 60,768 NumPy 2.5.3 cases / 1,226,968 checks and 191 permanent Lua checks.
Reference axes use one-based Lua positions and keyword parameters map to Lua
arguments. Added executable English/Spanish guides; foreign subclasses and full
NumPy scalar classes remain unsupported.

## 0.151.0-dev

Added lazy ndindex iteration over one-based Lua coordinate snapshots with
C-order traversal, independent iterator/shape state, scalar/zero/Boolean shape
semantics and checked dimension arguments. No Cartesian product count or eager
axis allocation is needed; logical rank is independent of ndarray rank limits.

Validated 1,254 NumPy 2.5.3 cases / 39,746 checks and 91 permanent Lua checks.
Reference coordinates are normalized to Lua positions; large products compare
bounded prefixes only. Native-only tests exercise huge lazy dimensions without
attempting unsafe upstream range allocation. Added executable EN/ES guides.

## 0.150.0-dev

Added fromfunction: builds dense coordinate views, invokes a Lua callable once
and forwards its return values without coercion. Supports descriptor/string
coordinate dtypes, callable objects, trailing Lua context parameters, nil arity,
mutable/read-only views and unchanged callback errors.

Validated 2,160 NumPy 2.5.3 cases / 1,172,364 checks and 103 permanent Lua checks.
Reference keyword context maps to Lua positional parameters; tuple results map
to Lua multiple returns. Added executable English/Spanish callback guides.

## 0.149.0-dev

Added indices, ix_ and argwhere through the native range, layout, assignment
and nonzero engines with a Lua orchestration module. Includes dense/sparse
coordinate grids, retained mesh views, Boolean selection positions, grouped
nonzero locations, scalar/nil behavior and checked high-rank shapes.

Coordinate grid data retains NumPy's zero origin. Boolean mesh and argwhere
locations retain LuaRay's one-based index convention with explicit reference
normalization. Validated 6,063 NumPy 2.5.3 cases / 474,263 checks and 150 permanent
Lua checks. Added executable English/Spanish coordinate/indexing guides.

## 0.148.0-dev

Added ndarray conj/conjugate methods: real numeric input retains identity,
complex input uses the native conjugate engine, and optional outputs preserve
assignment/casting, broadcasting, aliasing and read-only semantics.

Validated 28,140 NumPy 2.5.3 cases / 340,632 checks and 82 permanent Lua checks.
Twenty-four complex scalar reference results are explicitly normalized to the
existing Lua rank-zero ndarray convention; numerical bytes remain exact and
representation/writeability checks follow that declared adaptation. Expanded
and enabled execution of the English/Spanish component documentation.

## 0.147.0-dev

Added native per-item getfield/setfield views and writes with retained shape,
strides and storage ownership, checked byte offsets, broadcasting and alias
handling. Ordinary sequences retain CopyObject rank limits and partial-prefix
writes on equal-shape packing failures. Typed arrays keep unsafe array casts.

Preserved temporal scalar packing separately from array casting, including
signed item/bounds rules, date text truncation and duration cast width limits.
Shared full temporal scalar text formatting with the existing cast subsystem.
Validated 233,460 NumPy 2.5.3 cases / 2,680,078 exact checks, 104 permanent Lua
checks and native regressions. Added executable English/Spanish field guides.

## 0.146.0-dev

Added native `ndarray:byteswap` with independent ANYORDER copies or in-place
mutation, preserved dtype metadata, complete component payloads, Unicode code
points and source write ordering for overlapping views. Read-only in-place
requests fail even for empty arrays and no-op dtypes.

Corrected exact/bounds memory queries for zero-width strided arrays, retaining
the upstream reflected-address solver corner case. Validated 45,504 NumPy
2.5.3 cases / 262,320 exact checks across two reproducible corpora, 108 permanent
Lua checks and native regressions. Added executable English/Spanish guides.

## 0.145.0-dev

Added native `resize` and `ndarray:resize`: independent C-order repetition,
empty-input zero filling, physical in-place growth/shrink and checked storage
ownership. Lua aliases follow the same userdata; reallocation with live views
is blocked even when refcheck=false. Shape-only changes can retain shared storage.
Read-only Unicode growth is initialized deliberately; numeric tails stay unspecified.

Corrected default Unicode concatenation endian resolution and zero-width
reshape contiguity flags. Validated 18,248 NumPy 2.5.3 cases / 313,948 exact
checks, 156 permanent Lua checks and native ownership/boundary regressions.
Added executable English/Spanish resizing guides. All Lua docs use `lr`.

## 0.144.0-dev

Added native datetime/timedelta arange with common-unit resolution, calendar
conversion, relative endpoints, default ticks and checked allocation bounds.
Explicit numeric dtypes retain the source numeric dispatcher, temporal item
conversion and scalar/array packing distinctions. Existing legacy calls remain.

Corrected datetime metadata factors and common-class promotion. Temporal ufunc
inputs now enforce default same-kind casting separately from promotion. Shared
integer-item classification moved into the native datetime subsystem.

Validated 65,082 NumPy 2.5.3 cases / 301,408 exact checks across three corpora,
plus 98 permanent Lua checks and native regressions. Unsafe/oversized source
states are excluded explicitly. Added executable English/Spanish temporal guides.

## 0.143.0-dev

Extended arange to numeric rank-zero array arguments. Native dtype promotion
and arithmetic preserve the source distinctions between original arrays and
computed scalars, including initial packing bounds, intermediate precision and
complex length selection. Read-only and unaligned inputs stay unchanged;
results own independent writable storage. Temporal ranges remain pending.

Validated 17,508 NumPy 2.5.3 cases / 250,603 exact checks, 35 new permanent Lua
checks and native regressions. Significant longdouble bytes are exact; padding
is canonicalized in input fixtures and omitted from value comparisons. Added
executable English/Spanish documentation for typed range arguments.

## 0.142.0-dev

Expanded arange from the legacy stop-only helper to native numeric scalar
start/stop/step ranges, preserving legacy integer-stop/positional-dtype conversion
and adding descriptor and option-table controls. Supports numeric/Boolean/complex output with source
initial scalar conversion, effective typed increments, integer wrap and complex
length rules. Typed ndarray and temporal range arguments remain pending.

Validated 12,901 NumPy 2.5.3 cases / 129,151 exact checks and 125 permanent Lua
checks plus native regressions. Extended-precision padding bytes are excluded;
significant numeric payloads are checked exactly. Added executable EN/ES guides.

## 0.141.0-dev

Added the native `ndarray` constructor with owned allocation or retained C/F
buffers, byte offsets, positive/negative/zero strides and rank-one inference.
String buffers are pinned and read only. Zero-width S0/U0 descriptors retain
their width. Bounds and element products are checked before pointer formation;
unsafe upstream inferred layouts and invalid real buffers are rejected.

Validated 24,204 NumPy 2.5.3 cases / 240,870 exact checks, 62 permanent Lua
checks and a native ownership/range regression. Skipped 2,420 unsafe or
unverified upstream parameter states; these are not compatibility passes.
Added executable English/Spanish constructor documentation. Compatibility
remains partial; no foreign buffer, subclass or unsupported dtype protocols.

## 0.140.0-dev

Added immutable native dtype descriptors with scalar metadata, formatting,
equivalence and shared readers for core array/casting/selection APIs. Corrected
`float` to float64, native character/width aliases, equivalent integer aliases
and Unicode endian cast safety. Unicode allocations now honor NEEDS_INIT.
Unsized join/sampling outputs resolve real widths. Added timedelta sum/mean/
accumulation with NaT and checked overflow, and validated reduction dtype classes
before empty shortcuts. Documented the distinct legacy cumulative metadata rule.
Added native/Lua regressions, four differential corpora and English/Spanish guides.

## 0.139.0-dev

Added `shape`, `ndim` and `size` queries over native ndarray metadata and the
existing Lua array-like discovery path. Axis queries retain one-based positive
and negative-from-end conventions. Added tests for empty/ragged sequences,
rank-64 inputs, immutable buffers and huge zero-stride views without data
iteration, plus English/Spanish guides.

## 0.138.0-dev

Added `require` for C/F layout, alignment, writeability and storage ownership,
preserving suitable input identity and copying when needed. Fixed shared array
creation so dtype-changing ANYORDER conversions retain axis order separately
from same-dtype ANYORDER copies. Added regression and differential evidence for
immutable/unaligned buffers and English/Spanish memory-requirement guides.

## 0.137.0-dev

Added ndarray flag objects, write/alignment `setflags` and `isfortran`. Retained
logical root permissions across view lifetimes, distinguished existing writable
views from later re-enabling, and preserved alignment rollback on failed write
changes. Flag objects retain their arrays and source snapshot semantics. Added
native/Lua regressions and English/Spanish guides; writeback-if-copy mutation
remains explicitly unsupported.

## 0.136.0-dev

Added genuine zero-copy `frombuffer` for binary Lua strings and C-contiguous
ndarrays. External owners have explicit release callbacks, immutable string
storage is pinned through the last view, and creating coroutines may be collected
safely. Physical overlap detection now handles independently acquired owners.
Also fixed an earlier complex256 scalar-assignment temporary overflow exposed by
expanded instrumentation. Added native/Lua lifetime and alias tests plus an
English/Spanish buffer guide.

## 0.135.0-dev

Added native ndarray `item` and `fill`, with logical flat/coordinate indexing,
detached precision-preserving scalars, scalar packing before writes and alias
capture. Fixed shared datetime year/month calendar casts, defined source wrap
behavior and temporal text limits. Resolve temporal metadata before iteration,
including empty arrays, and preserve scalar/array false-mask distinctions.
Added maintained native/Lua tests and
English/Spanish guides for element access and filling.

## 0.134.0-dev

Added `array_equal`, `array_equiv`, `isclose` and `allclose` with source-derived
shape, broadcasting, scalar promotion and NaN rules. Added temporal isnan/isinf,
integer offset arithmetic/comparisons and preservation of completed overflow
writes. Added native/Lua regressions, exact extended-precision reference inputs
and executable English/Spanish equality guides.

## 0.133.0-dev

Added Lua-native `interp` with real/complex samples, guess-assisted searching,
optional slope caching, boundary fills, periodic normalization and source-derived
nonfinite fallbacks. Preserves safe/nonperiodic versus explicit/periodic dtype
conversion and typed rank-zero results. Added executable EN/ES guides. Periodic
sorting follows portable NumPy quicksort; differences from CPU-specific unstable
tie ordering remain documented and measured separately.

## 0.132.0-dev

Added Lua-native `angle` using typed real/imaginary views, native arctan2 and
optional degree scaling. Preserves complex signed-zero conventions and result
dtypes, with independent writable outputs. Extended the English/Spanish phase
guide with executable complex-phase and unwrap examples.

## 0.131.0-dev

Added Lua-native `unwrap` for phase continuity with selectable axes, periods,
discontinuity thresholds, source integer half-interval parity, typed promotion,
broadcasting and cumulative corrections. Added writable-copy and extreme-value
regressions plus executable English/Spanish phase guides.

## 0.130.0-dev

Added Lua-native `trapezoid` over native typed differences, arithmetic and
reductions. Supports coordinate/spacing arrays, axes and broadcasting, preserved
integer operation order, duration units/NaT and typed rank-zero results. Added
maintained regressions and executable English/Spanish integration guides.

## 0.129.0-dev

Added Lua-native `gradient` with uniform and uneven coordinates, selectable axes,
first/second-order endpoints, typed stencils, independent outputs and temporal
inputs. Added exact int64 duration division and common-unit float64 duration
ratios to native ufunc dispatch, including masks, NaT and aliased outputs.
Added executable English/Spanish gradient guides and expanded duration reference.

## 0.128.0-dev

Added Lua-native `diff` and `ediff1d` with repeated differences, one-based axes,
source dtype rules, boundary values, stable-empty termination and temporal/Boolean
behavior. Fixed shared multi-input trivial ufunc result allocation and
concatenate/stack stride ordering, including F/singleton/empty layouts. Added
executable EN/ES finite-difference guides and differential layout regressions.

## 0.127.0-dev

Added Lua-composed `mask_indices` over native creation, comparison and nonzero
kernels. Supports real writable callback inputs, unchanged parameter forwarding,
callable tables, sequence-return adaptation, reference text/time comparison and
one-based coordinate views. Added EN/ES guides; API inventory probes the public
Lua entry point rather than only the private native module.

## 0.126.0-dev

Added root `tensordot` with one-based arbitrary axis pairs, ordinary Lua inputs,
negative/zero counts and typed scalar results. Guarded native contraction shape
buffers against results above64 dimensions. Fixed common-unit conversion in dot,
added legacy raw-tick timedelta dot and rejected unsupported empty-result dtypes.
Added executable EN/ES guides and explicit BLAS/object-dtype comparison limits.

## 0.125.0-dev

Added `kron` with strong-array coercion, interleaved axes, typed multiplication,
C-order reshape, independent storage and reference rank boundaries. Added exact
int64 duration multiplication with NaT propagation and overflow validation.
The shared iterator now preserves defined error writes, negative in-place
traversal and legacy masked-run continuation. Temporal conversion checks pinned
intermediate int64 bounds. Added EN/ES block-product and duration guides;
undefined upstream buffered failure suffixes are explicitly excluded from parity.

## 0.124.0-dev

Added `fill_diagonal` with direct logical writes, repeated C-order values,
rectangular and higher-rank diagonals, historical tall-matrix wrap and live
overlapping reads. Reused typed assignment conversion for scalar bounds, string
parsing and complex-to-Boolean values. Added executable English/Spanish guides.

## 0.123.0-dev

Added `tril_indices`, `triu_indices` and both `_from` helpers with one-based,
independent contiguous coordinate vectors, rectangular matrices, empty-selection
layouts and pinned extreme-offset behavior. Extended executable EN/ES triangular
guides with real advanced reads and writes.

## 0.122.0-dev

Added `diag_indices` and `diag_indices_from` with shared one-based coordinate
vectors and actual advanced read/write integration. Fixed numeric, Boolean and
complex scalar assignment to fixed-width strings, and reused native formatting
for constructors to preserve precision, pure-imaginary notation and NaN spelling.
Added executable English/Spanish guides.

## 0.121.0-dev

Added native `eye` and `identity` with rectangular shapes, offset diagonals,
C/Fortran order, typed zero/one construction, CPU device validation and pinned
NumPy temporal-unit/empty-assignment behavior. Added EN/ES identity guides.

## 0.120.0-dev

Added native `vander` with source-ordered multiply accumulation, native-int dtype
promotion, increasing/decreasing columns, typed empty/string/duration edge cases,
and independently writable results. Added EN/ES polynomial-fitting examples.

## 0.119.0-dev

Added `tri`, `tril`, and `triu`, preserving boolean-to-dtype mask conversion,
KEEPORDER batch layouts, typed zeros, Unicode byte-order promotion, and defined
fixed-width index wrapping. Added EN/ES guides and differential boundary tests.

## 0.118.0-dev

Added root and ndarray `trace` with arbitrary axes, dtype/output handling, staged
alias-safe writes, and shared `linalg.trace` execution. Added timedelta reduction,
NaT propagation, unit conversion, legacy dtype resolution and EN/ES reference guides.

## 0.117.0-dev

Added `diagonal`, `diag`, `diagflat`, and `ndarray:diagonal`, including general axes,
read-only shared views, C-order flattening, dtype-preserving matrix construction,
and overflow checks. Added English/Spanish matrix documentation and numerical references.

## 0.116.0-dev

Added cross products and coordinate grids, including NumPy differential references,
shared-view checks, and directed ASan/UBSan validation.

[All releases and their original verification records](https://github.com/48hoursnonstop/luaray/releases)
remain available. Published tags and assets are unchanged.
