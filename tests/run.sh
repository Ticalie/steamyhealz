#!/bin/sh
# The addon's tests, under LuaJIT (Lua 5.1, like WoW).
cd "$(dirname "$0")/.." || exit 1
exec luajit tests/harness.lua . tests/*_test.lua
