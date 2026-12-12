-- Exercise the public entry points without loading an incompatible native module.
for _, name in ipairs({"luaray", "lunumpy"}) do
    local filename = assert(package.searchpath(name, package.path))
    local sandbox = setmetatable({_VERSION = "Lua 5.5", require = function()
        error("attempted native load")
    end}, {__index = _G})
    local ok, message = pcall(assert(loadfile(filename, "t", sandbox)))
    assert(not ok and message:find("LuaRay requires Lua 5.4", 1, true))
    assert(type(require(name).array) == "function")
end
