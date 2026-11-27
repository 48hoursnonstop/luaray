# Changes in 0.208

LuaRay 0.208.0-dev brings together the work since [0.192](release_192.md).

| Milestones | Changes |
| --- | --- |
| 0.193 | [Business-day offsets](business_day_offset.md) with custom calendars, rolling rules, and signed offsets. |
| 0.194–0.196 | [Native ndarray iteration](nditer.md) with traversal order, axis maps, allocated outputs, and bounded ranges. |
| 0.197–0.199 | Operand conversion, deferred writeback, and protection from overlapping writes. |
| 0.200–0.203 | Buffered reads and writes, contiguous blocks, delayed allocation, and masks. |
| 0.204–0.206 | Traversal views, logical axis projection, and buffered reductions along axes. |
| 0.207–0.208 | `lr.nested_iters` with linked cursors, direct writable views, and broadcast accumulators. |

The 16 new NumPy 2.5.5 reference files cover 9,987 cases and 571,447 checks.
The maintained suites and 671 Lua examples across the English and Spanish
guides passed. ASan and UBSan passed 118 cumulative reference files with
109 instrumented objects. The [validation notes](development/validation.md)
describe the test scope and the independent controls used for upstream
range, index, and mask discrepancies.

LuaRay exposes 506 of the 675 names in its scoped [API inventory](api_inventory.md).
The inventory measures availability. Behavioral coverage depends on the
operation, dtype, and options.
