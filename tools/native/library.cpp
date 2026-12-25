// What makes tools/vita/pictures.cpp and mixer.cpp one library, dgms.dll or dgms.so, for LÖVE on a PC and Android: require("dgms.pictures") and
// require("dgms.synth") find them in it. In the engine of the PS Vita they are built in, without this file.
//
// When LÖVE starts again or ends, Lua lets go of its libraries while their threads still wait for work. So it stays until the program ends:
// here on Windows, on Linux by the linker (-z nodelete in library.sh).
#ifdef _WIN32
#include <windows.h>

BOOL WINAPI DllMain(HINSTANCE self, DWORD why, LPVOID)
{
	HMODULE same;
	if (why == DLL_PROCESS_ATTACH)
		GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_PIN | GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS, (LPCWSTR) self, &same);
	return TRUE;
}
#endif
