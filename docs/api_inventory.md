<script setup>
import ApiInventory from "./.vitepress/theme/ApiInventory.vue"
</script>

# API availability inventory

Use the [reference by topic](reference.md) for signatures, usage and examples.

## Search names

<ApiInventory />

## Scope and evidence

The table comes from `compatibility/api_inventory.json`. It compares public
callable names in NumPy 2.5.5 with the compiled Lua module. It includes aliases
and types in the root, FFT, linear algebra and random modules’ `__all__` lists,
plus public ndarray, Generator and ufunc methods.

A match means you can call the name. See [validation](development/validation.md)
for the behaviors tested. Counts exclude constants, properties and dtype
variants. Some operations use other names such as `lr.add_accumulate`.
LuaRay uses Lua errors in place of `numpy.linalg.LinAlgError`.

The 2.6.0rc1 preview functions are documented separately under
[`lr.top_k`](along_axis.md#select-the-largest-or-smallest-values) and
[`lr.minmax`](along_axis.md#find-both-bounds).

The inventory counts [abstract scalar classes](dtypes.md#test-scalar-classes)
separately. These are read-only arguments to subtype checks. They have no
constructor and contribute zero to the callable count.
