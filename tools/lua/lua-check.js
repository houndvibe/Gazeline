// Usage: node lua-check.js <fengariDir> syntax <file...>   |   node lua-check.js <fengariDir> run <file>
const path = require("path");
const fs = require("fs");
const [fengariDir, mode, ...files] = process.argv.slice(2);
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require(path.join(fengariDir, "node_modules", "fengari"));

let failed = false;
for (const file of files) {
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);
  const src = fs.readFileSync(file);
  let status = lauxlib.luaL_loadbuffer(L, src, null, to_luastring("@" + file));
  if (status === lua.LUA_OK && mode === "run") {
    status = lua.lua_pcall(L, 0, 0, 0);
  }
  if (status !== lua.LUA_OK) {
    failed = true;
    console.log("ERROR " + file + ": " + lua.lua_tojsstring(L, -1));
  } else if (mode === "syntax") {
    console.log("OK " + file);
  }
}
process.exit(failed ? 1 : 0);
