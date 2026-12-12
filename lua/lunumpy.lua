-- Temporary compatibility alias. New code should use require("luaray").
if _VERSION ~= "Lua 5.4" then
    error("LuaRay requires Lua 5.4 (running " .. tostring(_VERSION) .. "). Use lua5.4.", 0)
end
return require("luaray_core")
