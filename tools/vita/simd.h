// The loops of convert.cpp and synth.cpp that do several px or samples at once: with SSE2 (every 64-bit PC), NEON (every 64-bit ARM, the Vita and
// most 32-bit phones), or one after the other, also with -DNO_SIMD. All three give the same bytes; tests/native_simd.cpp compares them.
// Only what every processor of a platform has, so nothing is chosen while the program runs. The Vita's waits long when a number goes from a NEON
// register to a usual one, so there are few of those.
#pragma once
#include <stddef.h>
#include <stdint.h>
#include <string.h>
#include <algorithm>

#ifndef NO_SIMD
#if defined(__SSE2__)
#include <emmintrin.h>
#define SIMD_SSE2
#elif defined(__ARM_NEON) || defined(__ARM_NEON__)
#include <arm_neon.h>
#define SIMD_NEON
#endif
#endif

namespace simd
{

#if defined(SIMD_SSE2)
static const char *const NAME = "SSE2";
#elif defined(SIMD_NEON)
static const char *const NAME = "NEON";
#else
static const char *const NAME = "none";
#endif

static inline uint32_t load32(const uint8_t *p)
{
	uint32_t v;
	memcpy(&v, p, 4);
	return v;
}
static inline uint64_t load64(const uint8_t *p)
{
	uint64_t v;
	memcpy(&v, p, 8);
	return v;
}

#ifdef SIMD_SSE2
static inline __m128i load(const void *p) { return _mm_loadu_si128((const __m128i *) p); }
static inline int sum(__m128i v)
{
	v = _mm_add_epi32(v, _mm_shuffle_epi32(v, 0x4E));
	return _mm_cvtsi128_si32(_mm_add_epi32(v, _mm_shuffle_epi32(v, 0xB1)));
}
#endif
#ifdef SIMD_NEON
static inline int sum(int32x4_t v)
{
	const int32x2_t half = vadd_s32(vget_low_s32(v), vget_high_s32(v));
	return vget_lane_s32(vpadd_s32(half, half), 0);
}
static inline bool any(uint32x4_t v)
{
	const uint32x2_t half = vorr_u32(vget_low_u32(v), vget_high_u32(v));
	return vget_lane_u32(vpmax_u32(half, half), 0) != 0;
}
#endif

// How many bytes are 0 in a and, if it is there, in b
static inline size_t holes(const uint8_t *a, const uint8_t *b, size_t n)
{
	size_t count = 0, i = 0;
#ifdef SIMD_SSE2
	const __m128i zero = _mm_setzero_si128();
	__m128i all = zero;
	for (; i + 16 <= n; i += 16)
	{
		const __m128i v = b ? _mm_or_si128(load(a + i), load(b + i)) : load(a + i);
		all = _mm_add_epi64(all, _mm_sad_epu8(_mm_sub_epi8(zero, _mm_cmpeq_epi8(v, zero)), zero));
	}
	uint64_t part[2];
	_mm_storeu_si128((__m128i *) part, all);
	count = (size_t) (part[0] + part[1]);
#elif defined(SIMD_NEON)
	uint32x4_t all = vdupq_n_u32(0); // of at most 64 MB (MOST in pictures.cpp)
	for (; i + 16 <= n; i += 16)
	{
		const uint8x16_t v = b ? vorrq_u8(vld1q_u8(a + i), vld1q_u8(b + i)) : vld1q_u8(a + i);
		all = vpadalq_u16(all, vpaddlq_u8(vshrq_n_u8(vceqq_u8(v, vdupq_n_u8(0)), 7)));
	}
	count = (uint32_t) sum(vreinterpretq_s32_u32(all));
#endif
	for (; i < n; i++)
		count += !a[i] && (!b || !b[i]);
	return count;
}

// rgba8 to rgb5a1. (31 v + 127) / 255 is the nearest of 32 steps
static inline void shorten(const uint8_t *rgba, uint16_t *out, size_t n)
{
	size_t i = 0;
#ifdef SIMD_SSE2
	const __m128i low = _mm_set1_epi32(0xFF00FF), steps = _mm_set1_epi16(31), half = _mm_set1_epi16(127), one = _mm_set1_epi16(1);
	const auto five = [&](__m128i v) { // two values of 16 bits in each px
		v = _mm_add_epi16(_mm_mullo_epi16(v, steps), half);
		return _mm_srli_epi16(_mm_add_epi16(_mm_add_epi16(v, one), _mm_srli_epi16(v, 8)), 8);
	};
	const auto four = [&](__m128i v) { // px, each in the lower 16 bits
		const __m128i rb = five(_mm_and_si128(v, low)), g = five(_mm_and_si128(_mm_srli_epi32(v, 8), _mm_set1_epi32(0xFF)));
		const __m128i r = _mm_slli_epi32(rb, 11), b = _mm_srli_epi32(rb, 15); // of r only the lower half counts
		v = _mm_or_si128(_mm_or_si128(r, _mm_slli_epi32(g, 6)), _mm_or_si128(b, _mm_srli_epi32(v, 31)));
		return _mm_srai_epi32(_mm_slli_epi32(v, 16), 16); // with its sign, as packs wants it
	};
	for (; i + 8 <= n; i += 8)
		_mm_storeu_si128((__m128i *) (out + i), _mm_packs_epi32(four(load(rgba + 4 * i)), four(load(rgba + 4 * i + 16))));
#elif defined(SIMD_NEON)
	const auto five = [](uint8x8_t c) {
		const uint16x8_t v = vmlal_u8(vdupq_n_u16(127), c, vdup_n_u8(31));
		return vshrq_n_u16(vaddq_u16(vaddq_u16(v, vdupq_n_u16(1)), vshrq_n_u16(v, 8)), 8);
	};
	for (; i + 8 <= n; i += 8)
	{
		const uint8x8x4_t c = vld4_u8(rgba + 4 * i);
		uint16x8_t v = vmovl_u8(vshr_n_u8(c.val[3], 7));
		v = vsliq_n_u16(v, five(c.val[2]), 1);
		v = vsliq_n_u16(v, five(c.val[1]), 6);
		vst1q_u16(out + i, vsliq_n_u16(v, five(c.val[0]), 11));
	}
#endif
	const auto nearest = [](int v) { return (v * 31 + 127) / 255; };
	for (; i < n; i++)
	{
		const uint8_t *p = rgba + 4 * i;
		out[i] = (uint16_t) (nearest(p[0]) << 11 | nearest(p[1]) << 6 | nearest(p[2]) << 1 | p[3] >> 7);
	}
}

// Whether one of 16 px is not see-through
static inline bool solid(const uint8_t *rgba)
{
#ifdef SIMD_SSE2
	const __m128i v = _mm_or_si128(_mm_or_si128(load(rgba), load(rgba + 16)), _mm_or_si128(load(rgba + 32), load(rgba + 48)));
	return _mm_movemask_epi8(_mm_cmpeq_epi32(_mm_srli_epi32(v, 24), _mm_setzero_si128())) != 0xFFFF;
#elif defined(SIMD_NEON)
	const uint8x16_t v = vorrq_u8(vorrq_u8(vld1q_u8(rgba), vld1q_u8(rgba + 16)), vorrq_u8(vld1q_u8(rgba + 32), vld1q_u8(rgba + 48)));
	return any(vshrq_n_u32(vreinterpretq_u32_u8(v), 24));
#else
	uint8_t v = 0;
	for (int i = 0; i < 16; i++)
		v |= rgba[4 * i + 3];
	return v != 0;
#endif
}

// The first of n px that is not see-through, n: none; and the last, -1: none
static inline int first(const uint8_t *rgba, int n)
{
	int x = 0;
	while (x + 16 <= n && !solid(rgba + 4 * x))
		x += 16;
	while (x < n && !rgba[4 * x + 3])
		x++;
	return x;
}
static inline int last(const uint8_t *rgba, int n)
{
	while (n >= 16 && !solid(rgba + 4 * (n - 16)))
		n -= 16;
	while (n > 0 && !rgba[4 * n - 1])
		n--;
	return n - 1;
}

// Line y of a picture: for each px that is not see-through, first becomes y if it is still -1, and last becomes y
static inline void columns(const uint8_t *rgba, int n, int y, int *first, int *last)
{
	int x = 0;
#ifdef SIMD_SSE2
	const __m128i zero = _mm_setzero_si128(), line = _mm_set1_epi32(y);
	for (; x + 4 <= n; x += 4)
	{
		const __m128i empty = _mm_cmpeq_epi32(_mm_srli_epi32(load(rgba + 4 * x), 24), zero), f = load(first + x), l = load(last + x);
		const __m128i begins = _mm_andnot_si128(empty, _mm_cmplt_epi32(f, zero));
		_mm_storeu_si128((__m128i *) (first + x), _mm_or_si128(_mm_and_si128(begins, line), _mm_andnot_si128(begins, f)));
		_mm_storeu_si128((__m128i *) (last + x), _mm_or_si128(_mm_and_si128(empty, l), _mm_andnot_si128(empty, line)));
	}
#elif defined(SIMD_NEON)
	const int32x4_t line = vdupq_n_s32(y);
	for (; x + 4 <= n; x += 4)
	{
		const uint32x4_t full = vcgeq_u32(vreinterpretq_u32_u8(vld1q_u8(rgba + 4 * x)), vdupq_n_u32(1u << 24));
		const int32x4_t f = vld1q_s32(first + x);
		vst1q_s32(first + x, vbslq_s32(vandq_u32(full, vcltq_s32(f, vdupq_n_s32(0))), line, f));
		vst1q_s32(last + x, vbslq_s32(full, line, vld1q_s32(last + x)));
	}
#endif
	for (; x < n; x++)
		if (rgba[4 * x + 3])
		{
			if (first[x] < 0)
				first[x] = y;
			last[x] = y;
		}
}

// BC1 --------------------------------------------------------------------------------------------------------------------------------------------

// Red, green and blue of 16 px, which lie one after the other: the lowest and highest, the sum, and the sum of the products with green
struct Range
{
	int low[3], high[3], sum[3], green[3];
};
static inline void measure(const uint8_t *px, Range &r)
{
#ifdef SIMD_SSE2
	const __m128i byte = _mm_set1_epi32(0xFF);
	__m128i low = load(px), high = low, s[3], p[3];
	for (int k = 0; k < 3; k++)
		s[k] = p[k] = _mm_setzero_si128();
	for (int y = 0; y < 4; y++)
	{
		const __m128i v = load(px + 16 * y);
		low = _mm_min_epu8(low, v), high = _mm_max_epu8(high, v);
		const __m128i c[3] = {_mm_and_si128(v, byte), _mm_and_si128(_mm_srli_epi32(v, 8), byte), _mm_and_si128(_mm_srli_epi32(v, 16), byte)};
		for (int k = 0; k < 3; k++)
			s[k] = _mm_add_epi32(s[k], c[k]), p[k] = _mm_add_epi32(p[k], _mm_madd_epi16(c[k], c[1]));
	}
	low = _mm_min_epu8(low, _mm_shuffle_epi32(low, 0x4E)), high = _mm_max_epu8(high, _mm_shuffle_epi32(high, 0x4E));
	low = _mm_min_epu8(low, _mm_shuffle_epi32(low, 0xB1)), high = _mm_max_epu8(high, _mm_shuffle_epi32(high, 0xB1));
	const uint32_t a = _mm_cvtsi128_si32(low), b = _mm_cvtsi128_si32(high);
	for (int k = 0; k < 3; k++)
		r.low[k] = a >> 8 * k & 255, r.high[k] = b >> 8 * k & 255, r.sum[k] = sum(s[k]), r.green[k] = sum(p[k]);
#elif defined(SIMD_NEON)
	const uint8x16x4_t v = vld4q_u8(px);
	const uint8x8_t gl = vget_low_u8(v.val[1]), gh = vget_high_u8(v.val[1]);
	uint8x8_t low[3], high[3];
	int32x2_t s[3], p[3];
	const auto half = [](uint32x4_t v) { return vreinterpret_s32_u32(vadd_u32(vget_low_u32(v), vget_high_u32(v))); };
	for (int k = 0; k < 3; k++)
	{
		const uint8x8_t l = vget_low_u8(v.val[k]), h = vget_high_u8(v.val[k]);
		low[k] = vmin_u8(l, h), high[k] = vmax_u8(l, h);
		s[k] = half(vpaddlq_u16(vaddl_u8(l, h)));
		p[k] = half(vpadalq_u16(vpaddlq_u16(vmull_u8(l, gl)), vmull_u8(h, gh)));
	}
	// The lowest of each colour in the first three bytes, then the highest
	const uint8x8_t least = vpmin_u8(vpmin_u8(low[0], low[1]), vpmin_u8(low[2], low[2]));
	const uint8x8_t most = vpmax_u8(vpmax_u8(high[0], high[1]), vpmax_u8(high[2], high[2]));
	uint8_t ends[16];
	int sums[8];
	vst1q_u8(ends, vcombine_u8(vpmin_u8(least, least), vpmax_u8(most, most)));
	vst1q_s32(sums, vcombine_s32(vpadd_s32(s[0], s[1]), vpadd_s32(s[2], s[2])));
	vst1q_s32(sums + 4, vcombine_s32(vpadd_s32(p[0], p[1]), vpadd_s32(p[2], p[2])));
	for (int k = 0; k < 3; k++)
		r.low[k] = ends[k], r.high[k] = ends[8 + k], r.sum[k] = sums[k], r.green[k] = sums[4 + k];
#else
	for (int k = 0; k < 3; k++)
	{
		r.low[k] = 255, r.high[k] = r.sum[k] = r.green[k] = 0;
		for (int i = 0; i < 16; i++)
		{
			const int v = px[4 * i + k];
			r.low[k] = std::min(r.low[k], v), r.high[k] = std::max(r.high[k], v);
			r.sum[k] += v, r.green[k] += v * px[4 * i + 1];
		}
	}
#endif
}

// Where red * w[0] + green * w[1] + blue * w[2] of each of the 16 px lies: below limit[0] gives 1, then 3, then 2, from limit[2] on 0, two bits
// for each px. false: one of them is just at a tie[]
static inline bool choose(const uint8_t *px, const int w[3], const int limit[3], const int tie[3], uint8_t rows[4])
{
	const bool ask = tie[0] != INT32_MIN || tie[1] != INT32_MIN || tie[2] != INT32_MIN;
#ifdef SIMD_SSE2
	static const uint8_t SPREAD[16] = {0, 1, 4, 5, 16, 17, 20, 21, 64, 65, 68, 69, 80, 81, 84, 85};
	const __m128i rb = _mm_set1_epi32((int) ((uint32_t) w[2] << 16 | (w[0] & 0xFFFF))), g = _mm_set1_epi32(w[1] & 0xFFFF);
	const __m128i a = _mm_set1_epi32(limit[0]), b = _mm_set1_epi32(limit[1]), c = _mm_set1_epi32(limit[2]);
	__m128i ties = _mm_setzero_si128();
	for (int y = 0; y < 4; y++)
	{
		const __m128i p = load(px + 16 * y);
		const __m128i v = _mm_add_epi32(_mm_madd_epi16(_mm_and_si128(p, _mm_set1_epi32(0xFF00FF)), rb),
			_mm_madd_epi16(_mm_and_si128(_mm_srli_epi32(p, 8), _mm_set1_epi32(0xFF)), g));
		const __m128i low = _mm_cmpgt_epi32(b, v), high = _mm_andnot_si128(_mm_cmpgt_epi32(a, v), _mm_cmpgt_epi32(c, v));
		rows[y] = (uint8_t) (SPREAD[_mm_movemask_ps(_mm_castsi128_ps(low))] | SPREAD[_mm_movemask_ps(_mm_castsi128_ps(high))] << 1);
		if (ask)
			for (int k = 0; k < 3; k++)
				ties = _mm_or_si128(ties, _mm_cmpeq_epi32(v, _mm_set1_epi32(tie[k])));
	}
	return _mm_movemask_epi8(ties) == 0;
#elif defined(SIMD_NEON)
	static const uint8_t LOW[8] = {1, 4, 16, 64, 1, 4, 16, 64}, HIGH[8] = {2, 8, 32, 128, 2, 8, 32, 128};
	const int32x4_t a = vdupq_n_s32(limit[0]), b = vdupq_n_s32(limit[1]), c = vdupq_n_s32(limit[2]);
	uint32x4_t ties = vdupq_n_u32(0);
	uint8x8_t bits[2];
	for (int half = 0; half < 2; half++)
	{
		const uint8x8x4_t p = vld4_u8(px + 32 * half);
		const int16x8_t red = vreinterpretq_s16_u16(vmovl_u8(p.val[0])), green = vreinterpretq_s16_u16(vmovl_u8(p.val[1])),
			blue = vreinterpretq_s16_u16(vmovl_u8(p.val[2]));
		int32x4_t v[2] = {vmull_n_s16(vget_low_s16(red), (int16_t) w[0]), vmull_n_s16(vget_high_s16(red), (int16_t) w[0])};
		v[0] = vmlal_n_s16(vmlal_n_s16(v[0], vget_low_s16(green), (int16_t) w[1]), vget_low_s16(blue), (int16_t) w[2]);
		v[1] = vmlal_n_s16(vmlal_n_s16(v[1], vget_high_s16(green), (int16_t) w[1]), vget_high_s16(blue), (int16_t) w[2]);
		uint16x4_t low[2], high[2];
		for (int i = 0; i < 2; i++)
		{
			low[i] = vmovn_u32(vcltq_s32(v[i], b));
			high[i] = vmovn_u32(vandq_u32(vcgeq_s32(v[i], a), vcltq_s32(v[i], c)));
			if (ask)
				for (int k = 0; k < 3; k++)
					ties = vorrq_u32(ties, vceqq_s32(v[i], vdupq_n_s32(tie[k])));
		}
		const uint8x8_t l = vmovn_u16(vcombine_u16(low[0], low[1])), h = vmovn_u16(vcombine_u16(high[0], high[1]));
		bits[half] = vorr_u8(vand_u8(l, vld1_u8(LOW)), vand_u8(h, vld1_u8(HIGH)));
	}
	const uint8x8_t pairs = vpadd_u8(bits[0], bits[1]);
	vst1_lane_u32((uint32_t *) (void *) rows, vreinterpret_u32_u8(vpadd_u8(pairs, pairs)), 0);
	return !ask || !any(ties);
#else
	static const uint8_t CODE[4] = {1, 3, 2, 0};
	bool fine = true;
	memset(rows, 0, 4);
	for (int i = 0; i < 16; i++, px += 4)
	{
		const int v = px[0] * w[0] + px[1] * w[1] + px[2] * w[2];
		rows[i / 4] |= CODE[(v >= limit[0]) + (v >= limit[1]) + (v >= limit[2])] << 2 * (i % 4);
		if (ask)
			fine = fine && v != tie[0] && v != tie[1] && v != tie[2];
	}
	return fine;
#endif
}

// Sound ------------------------------------------------------------------------------------------------------------------------------------------

// Every operation is that of the plain loop in synth.cpp, on four samples, so that each is rounded as there. They return how many they have done;
// synth.cpp does the rest.

// L and R += the wave at k and part / 2^32, going on by whole + rest / 2^32 for each sample, times l and r
static inline int mix(const int16_t *s, int &k, uint32_t &part, int whole, uint32_t rest, float l, float r, float *L, float *R, int n)
{
	int i = 0;
#if defined(SIMD_SSE2) || defined(SIMD_NEON)
	const uint64_t step = (uint64_t) (uint32_t) whole << 32 | rest;
	uint64_t at = (uint64_t) (uint32_t) k << 32 | part;
	const uint32_t ways[4] = {part, part + rest, part + 2 * rest, part + 3 * rest};
#ifdef SIMD_SSE2
	__m128i parts = load(ways);
	const __m128i four = _mm_set1_epi32((int) (4 * rest));
	const __m128 left = _mm_set1_ps(l), right = _mm_set1_ps(r), unit = _mm_set1_ps(1.0f / 16777216);
	const auto two = [&]() { // the next sample with the one behind it
		int32_t v;
		memcpy(&v, s + (at >> 32), 4);
		at += step;
		return _mm_cvtsi32_si128(v);
	};
	for (; i + 4 <= n; i += 4)
	{
		const __m128i v0 = two(), v1 = two(), v2 = two(), v3 = two();
		const __m128i v = _mm_unpacklo_epi64(_mm_unpacklo_epi32(v0, v1), _mm_unpacklo_epi32(v2, v3));
		const __m128i a = _mm_srai_epi32(_mm_slli_epi32(v, 16), 16);
		const __m128 way = _mm_mul_ps(_mm_cvtepi32_ps(_mm_srli_epi32(parts, 8)), unit);
		const __m128 x = _mm_add_ps(_mm_cvtepi32_ps(a), _mm_mul_ps(_mm_cvtepi32_ps(_mm_sub_epi32(_mm_srai_epi32(v, 16), a)), way));
		_mm_storeu_ps(L + i, _mm_add_ps(_mm_loadu_ps(L + i), _mm_mul_ps(x, left)));
		_mm_storeu_ps(R + i, _mm_add_ps(_mm_loadu_ps(R + i), _mm_mul_ps(x, right)));
		parts = _mm_add_epi32(parts, four);
	}
#else
	uint32x4_t parts = vld1q_u32(ways);
	const uint32x4_t four = vdupq_n_u32(4 * rest);
	for (; i + 4 <= n; i += 4)
	{
		int16x4x2_t v = {{vdup_n_s16(0), vdup_n_s16(0)}}; // four samples, and the ones behind them
		v = vld2_lane_s16(s + (at >> 32), v, 0), at += step;
		v = vld2_lane_s16(s + (at >> 32), v, 1), at += step;
		v = vld2_lane_s16(s + (at >> 32), v, 2), at += step;
		v = vld2_lane_s16(s + (at >> 32), v, 3), at += step;
		const float32x4_t way = vmulq_n_f32(vcvtq_f32_u32(vshrq_n_u32(parts, 8)), 1.0f / 16777216);
		const float32x4_t x = vaddq_f32(vcvtq_f32_s32(vmovl_s16(v.val[0])), vmulq_f32(vcvtq_f32_s32(vsubl_s16(v.val[1], v.val[0])), way));
		vst1q_f32(L + i, vaddq_f32(vld1q_f32(L + i), vmulq_n_f32(x, l)));
		vst1q_f32(R + i, vaddq_f32(vld1q_f32(R + i), vmulq_n_f32(x, r)));
		parts = vaddq_u32(parts, four);
	}
#endif
	k = (int) (at >> 32), part = (uint32_t) at;
#else
	(void) s, (void) k, (void) part, (void) whole, (void) rest, (void) l, (void) r, (void) L, (void) R, (void) n;
#endif
	return i;
}

// Both sides in turns as 16 bits, SOME samples at a time while none of them is louder than most
static const int SOME = 16;
static inline int quiet(const float *L, const float *R, float most, int16_t *out, int n)
{
	int i = 0;
#ifdef SIMD_SSE2
	const __m128 sign = _mm_set1_ps(-0.0f), limit = _mm_set1_ps(most), full = _mm_set1_ps(32767.0f);
	for (; i + SOME <= n; i += SOME)
	{
		__m128 loud = _mm_setzero_ps();
		for (int j = i; j < i + SOME; j += 4)
			loud = _mm_max_ps(loud, _mm_max_ps(_mm_andnot_ps(sign, _mm_loadu_ps(L + j)), _mm_andnot_ps(sign, _mm_loadu_ps(R + j))));
		if (_mm_movemask_ps(_mm_cmpgt_ps(loud, limit)))
			break;
		for (int j = i; j < i + SOME; j += 4)
		{
			const __m128i l = _mm_cvttps_epi32(_mm_mul_ps(_mm_loadu_ps(L + j), full)), r = _mm_cvttps_epi32(_mm_mul_ps(_mm_loadu_ps(R + j), full));
			_mm_storeu_si128((__m128i *) (out + 2 * j), _mm_packs_epi32(_mm_unpacklo_epi32(l, r), _mm_unpackhi_epi32(l, r)));
		}
	}
#elif defined(SIMD_NEON)
	for (; i + SOME <= n; i += SOME)
	{
		float32x4_t loud = vdupq_n_f32(0);
		for (int j = i; j < i + SOME; j += 4)
			loud = vmaxq_f32(loud, vmaxq_f32(vabsq_f32(vld1q_f32(L + j)), vabsq_f32(vld1q_f32(R + j))));
		if (any(vcgtq_f32(loud, vdupq_n_f32(most))))
			break;
		for (int j = i; j < i + SOME; j += 4)
		{
			int16x4x2_t v;
			v.val[0] = vmovn_s32(vcvtq_s32_f32(vmulq_n_f32(vld1q_f32(L + j), 32767.0f)));
			v.val[1] = vmovn_s32(vcvtq_s32_f32(vmulq_n_f32(vld1q_f32(R + j), 32767.0f)));
			vst2_s16(out + 2 * j, v);
		}
	}
#else
	(void) L, (void) R, (void) most, (void) out, (void) n;
#endif
	return i;
}

} // namespace simd
