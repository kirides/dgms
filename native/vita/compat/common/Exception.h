// tools/vita/vgx/ was written for LÖVE: what it throws
#pragma once
#include <cstdarg>
#include <cstdio>
#include <stdexcept>

namespace love {
struct Exception : std::runtime_error {
	__attribute__((format(printf, 2, 3))) Exception(const char *format, ...) : std::runtime_error("")
	{
		char text[1024];
		va_list a;
		va_start(a, format);
		vsnprintf(text, sizeof text, format, a);
		va_end(a);
		std::runtime_error::operator=(std::runtime_error(text));
	}
};
} // namespace love
