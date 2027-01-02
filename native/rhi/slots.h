// What a backend keeps under the numbers it gives out: 0 is none, and those that were dropped are used again
#pragma once
#include <cstdint>
#include <utility>
#include <vector>

namespace dgms::rhi {
template <class T> struct Slots {
	std::vector<T> all{1};
	std::vector<uint32_t> free;
	uint32_t add(T t)
	{
		if (free.empty()) {
			all.push_back(std::move(t));
			return uint32_t(all.size() - 1);
		}
		uint32_t n = free.back();
		free.pop_back();
		all[n] = std::move(t);
		return n;
	}
	void drop(uint32_t n)
	{
		all[n] = T();
		free.push_back(n);
	}
	T &operator[](uint32_t n) { return all[n]; }
};
} // namespace dgms::rhi
