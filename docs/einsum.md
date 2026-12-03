---
docs_examples: true
---

# Einstein summation

`lr.einsum(subscripts, operands..., options)` evaluates a tensor
contraction. Each letter labels one axis. Axes whose labels are
absent from the output are summed. If the output is omitted, labels
that appear exactly once are kept in alphabetical order.

```lua
local lr = require("luaray")
local a = lr.array({{1, 2}, {3, 4}})
local b = lr.array({{5, 6}, {7, 8}})
local product = lr.einsum("ij,jk->ik", a, b)
assert(lr.array_equal(product, {{19, 22}, {43, 50}}))
assert(lr.einsum("ii", a) == 5)
```

Repeated labels within one operand select a diagonal and require equal
axis lengths. An ellipsis matches unnamed axes, which broadcast from the
right. Include its ellipsis in the output when it represents one or
more axes. A single-operand permutation or diagonal without a sum
returns a view when `out` is omitted.

```lua
local diagonal = lr.einsum("ii->i", a)
assert(lr.shares_memory(diagonal, a))
local batch = lr.stack({a, b})
assert(lr.array_equal(lr.einsum("...ij,jk->...ik", batch, b), lr.matmul(batch, b)))
```

Pass `dtype` to choose the calculation dtype, `casting` to choose the
conversion rule and `order` to choose the result layout. The defaults
are safe casting and keep-order layout. Pass a writable ndarray as `out`
to store the result in that array. When no calculation dtype is given,
the output dtype participates in promotion. A direct native contraction is the default. The supported subscript form is the string form.

## Planning contraction order

`lr.einsum_path(subscripts, operands..., options)` returns a path and a
table of estimated costs. Each step uses 1-based positions in the current
operand list. Remove the selected operands and append their contraction
result before interpreting the next step.

```lua
local x = lr.ones({15, 4})
local y = lr.ones({4, 7})
local z = lr.ones({7, 3})
local path, costs = lr.einsum_path("ij,jk,kl->il", x, y, z)
assert(path[1] == "einsum_path")
assert(path[2][1] == 2 and path[2][2] == 3)
assert(costs.optimized_flops == 529)
assert(costs.largest_intermediate == 45)
```

The planner defaults to `optimize = "greedy"`. Choose `false` for a single
contraction, `"optimal"` for exhaustive search with up to seven operands,
or `{"greedy", max_elements}` to constrain intermediate sizes during
search. If the budget leaves no eligible pair, the remaining operands
are contracted in one step. An explicit path can also be passed as
`optimize` to validate it and calculate its costs. The report includes
`naive_flops`, `optimized_flops`, `naive_scaling`, `optimized_scaling`,
`largest_intermediate`, `speedup`, and per-step estimates in `steps`.

Pass `{optimize = path}` to `lr.einsum` to execute a saved path. It also
accepts `true`, an optimizer name or an optimizer and memory limit.
Only the final step writes to `out`.

```lua
local output = lr.einsum("ij,jk,kl->il", x, y, z, {optimize = path})
assert(output.shape[1] == 15 and output.shape[2] == 3)
assert(output:tolist()[1][1] == 28)
```

## Validation

**1,041 cases / 33,943 checks** passed with NumPy 2.5.5. The checks cover the direct string form, repeated and implicit labels, ellipsis broadcasting, writable views, dtype and output casting, empty contractions and finite rounding budgets. The planner has been compared against NumPy 2.5.5 in 708 cases and 15,058 checks. LuaRay returns a numeric report table. Planned execution passed 236 cases and 1,307 checks. Contractions use LuaRay’s strided native engine. NumPy can use matrix multiplication for pair stages, so rounding and the `order = "K"` layout can differ. Alternate subscript-list notation remains unimplemented.
