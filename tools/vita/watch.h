// What watch.cpp looks at when no picture comes any more
#pragma once
#include <stdint.h>

#define VITA_CALLS 16
extern volatile uint32_t vita_pictures;              // so many have been shown
extern const void *volatile vita_calls[VITA_CALLS];  // the functions Lua called last
extern volatile uint32_t vita_callCount, vita_stackMark; // how many, and where the stack was at the last one
void vita_watchThis();                               // the calling thread is looked at, too
