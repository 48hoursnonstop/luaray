local lr = require("luaray")
for name in ("generic number integer signedinteger unsignedinteger inexact floating complexfloating flexible character"):gmatch("%S+") do
  local cls = lr[name]
  assert(rawequal(cls,lr.types[name]))
  assert(cls.name == name and tostring(cls) == name)
  assert(lr.generic:accepts(cls) and cls:accepts(cls))
  assert(not pcall(lr.dtype,cls))
  assert(not pcall(function() cls.name = "int32" end))
  assert(not pcall(function() cls() end))
end
assert(lr.issubdtype(lr.types.int32,lr.integer))
assert(lr.issubdtype(lr.unsignedinteger,lr.number))
assert(not lr.issubdtype(lr.number,lr.integer))
assert(not lr.number:accepts("bool"))
assert(lr.signedinteger:accepts("timedelta64[h]"))
assert(not lr.integer:accepts("datetime64[h]"))
assert(lr.character:accepts("U7") and lr.flexible:accepts("S2"))
assert(lr.issubdtype("str_",lr.dtype("U8")))
assert(lr.issubdtype(lr.dtype("S7"),"bytes_"))
assert(not lr.issubdtype("q","l"))
assert(not pcall(lr.issubdtype,"integer\0bad",lr.generic))
assert(not pcall(lr.issubdtype,lr.arange(4),lr.integer))
assert(lr.typename("O")=="object" and lr.typename("d")=="double precision")
for _,key in ipairs({"e","ff","m","M","\0","",false,3}) do
  assert(not pcall(lr.typename,key))
end
