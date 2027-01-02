# Meshes with fewer triangles out of the corners they have already: meshoptimizer (https://github.com/zeux/meshoptimizer, MIT), which
# has to be built once as a library:
#   clang++ -O2 -shared -DMESHOPTIMIZER_API="__declspec(dllexport)" -o meshopt.dll meshoptimizer/src/*.cpp
# It is looked for beside this file, or where MESHOPT says.
import ctypes as C
import os

import numpy as np

lib = C.CDLL(os.path.abspath(os.environ.get("MESHOPT") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "meshopt.dll")))
P, Z = C.c_void_p, C.c_size_t
_simplify, _cache = lib.meshopt_simplifyWithAttributes, lib.meshopt_optimizeVertexCache
_simplify.restype = Z
_simplify.argtypes = [P, P, Z, P, Z, Z, P, Z, P, Z, P, Z, C.c_float, C.c_uint, P]
_cache.restype, _cache.argtypes = None, [P, P, Z, Z]
ABSOLUTE, PRUNE, PERMISSIVE = 4, 8, 32


def simplify(t, p, error, lock=None, values=None, weights=None, least=0, options=ABSOLUTE):
    """t: triangles (n x 3) of the corners p. Fewer triangles of the same corners, no surface further than error from where it was.
    values, weights: what else should stay as it is at the corners, like a colour; lock: corners that stay"""
    if not len(t): return t
    used, i = np.unique(t, return_inverse=True); i = np.ascontiguousarray(i, np.uint32).ravel()
    q = np.ascontiguousarray(p[used], np.float32); out = np.empty(len(i), np.uint32); a = w = l = None; n = 0
    if values is not None: a = np.ascontiguousarray(values[used], np.float32); w = np.ascontiguousarray(weights, np.float32); n = a.shape[1]
    if lock is not None: l = np.ascontiguousarray(lock[used], np.uint8)
    at = lambda x: None if x is None else x.ctypes.data
    k = _simplify(at(out), at(i), len(i), at(q), len(q), 12, at(a), n * 4, at(w), n, at(l), int(least) * 3, error, options, None)
    return used[out[:k]].reshape(-1, 3)


def ordered(t):
    """neighbours soon after each other: the graphics chip still has their corners"""
    if not len(t): return t
    used, i = np.unique(t, return_inverse=True); i = np.ascontiguousarray(i, np.uint32).ravel(); out = np.empty(len(i), np.uint32)
    _cache(out.ctypes.data, i.ctypes.data, len(i), len(used))
    return used[out].reshape(-1, 3)
