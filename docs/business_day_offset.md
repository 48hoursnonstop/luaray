---
docs_examples: true
---

# Shifting dates by business days

Use `lr.busday_offset(dates, offsets, options)` to move dates forward or backward
on a business-day calendar. The function first adjusts each input date according
to `roll`. It then moves by the requested number of business days. An offset
of zero applies the adjustment alone.

```lua
local lr = require("luaray")
local friday = lr.busday_offset("2021-07-31", 0, {roll = "modifiedfollowing"})
assert(tostring(friday) == "2021-07-30")

local calendar = lr.busdaycalendar {holidays = {"2026-11-23"}}
local next_day = lr.busday_offset("2026-11-20", 1, {calendar = calendar})
assert(tostring(next_day) == "2026-11-24")
```

## Adjust a non-business day

| `roll` | What happens |
| --- | --- |
| `"raise"` (default) | Raise a Lua error for a non-business day or NaT. |
| `"nat"` | Return NaT for a non-business day or NaT. |
| `"following"`, `"forward"` | Adjust to the next business day. |
| `"preceding"`, `"backward"` | Adjust to the previous business day. |
| `"modifiedfollowing"` | Try following. If the month changes, use preceding. |
| `"modifiedpreceding"` | Try preceding. If the month changes, use following. |

With a rule other than `"raise"`, NaT stays NaT. Pass a calendar through
`options.calendar`, or supply `weekmask` and `holidays` directly. The default
calendar uses Monday through Friday. See [business-day calendars](business_days.md)
for mask formats and holiday normalization.

## Broadcast dates and offsets

Date strings and date arrays safely castable to `datetime64[D]` are accepted.
Offsets can be Lua numbers, booleans, decimal integer strings, nested sequences or
arrays safely castable to `int64`. A plain fractional Lua number truncates toward
zero. A typed floating-point array is rejected by safe casting.

```lua
local dates = lr.array({{"1970-01-01"}, {"1970-01-06"}}, "datetime64[D]")
local result = lr.busday_offset(dates, {-1, 0, 1})
assert(lr.array_equal(result:astype("int64"), {{-1, 0, 1}, {4, 5, 6}}))
```

A scalar query returns a LuaRay datetime scalar. An array query returns a
`datetime64[D]` array. Pass a writable `out` array with a compatible dtype and
shape to reuse it. Calendar evaluation completes before the result is copied
to `out`. A failed roll or a date beyond the representable tick range raises
an error. To measure a span instead, use [business-day counts](business_day_count.md).

## Validation

579 cases and 8,670 checks passed against NumPy 2.5.5, including all roll rules,
month boundaries, holidays, NaT, signed offsets, broadcasting, dtype checks and
output layouts. Separate native checks cover the limits of signed 64-bit ticks.
