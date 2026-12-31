#include "types.h"

namespace dgms {

std::vector<String *> fieldNames(const char *list)
{
	std::vector<String *> out;
	for (const char *p = list; *p;) {
		while (*p == ' ' || *p == ',' || *p == '\n' || *p == '\t') p++;
		const char *from = p;
		while (*p && *p != ',' && *p != ' ' && *p != '\n' && *p != '\t') p++;
		if (p > from) out.push_back(intern({ from, (size_t) (p - from) }));
	}
	return out;
}

} // namespace dgms
