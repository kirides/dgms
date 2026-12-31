// What only the PS Vita has: vita.cpp
#pragma once
#include "rhi/rhi.h"
#include <vector>
struct lua_State;

namespace dgms::vita {
std::vector<char *> words();    // first of all: clocks, folders, the log and what args.txt says
rhi::Window openGl();           // starts vitaGL
void sync(int interval);
void openModules(lua_State *L); // vita.power, vita.memory, vita.keyboard
[[noreturn]] void end(bool again);
} // namespace dgms::vita
