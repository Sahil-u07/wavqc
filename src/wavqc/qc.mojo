from std.collections import List
from std.math import sqrt

comptime W = 16


@fieldwise_init
struct WindowStats(Copyable, Movable):
    var start: Int
    var count: Int
    var clipped: Int
    var mean: Float64
    var rms: Float64


@fieldwise_init
struct QcParams(Copyable, Movable):
    var clip_level: Int  # |sample| at or above this counts as clipped
    var max_clip_fraction: Float64
    var min_rms: Float64  # below this the window is treated as dead or silent
    var max_abs_mean: Float64  # DC offset limit

    @staticmethod
    fn defaults() -> QcParams:
        return QcParams(32767, 0.001, 1.0, 1000.0)


fn window_stats(
    ptr: UnsafePointer[Int16, ImmutAnyOrigin],
    start: Int,
    count: Int,
    clip_level: Int,
) -> WindowStats:
    var s = SIMD[DType.int64, W](0)
    var sq = SIMD[DType.int64, W](0)
    var clip = SIMD[DType.int64, W](0)
    var lim = SIMD[DType.int64, W](clip_level)
    var i = 0
    while i + W <= count:
        var v = ptr.load[width=W](start + i).cast[DType.int64]()
        s += v
        sq += v * v
        clip += abs(v).ge(lim).cast[DType.int64]()
        i += W
    var total = s.reduce_add()
    var total_sq = sq.reduce_add()
    var clipped = Int(clip.reduce_add())
    while i < count:
        var x = Int64(ptr[start + i])
        total += x
        total_sq += x * x
        if abs(x) >= Int64(clip_level):
            clipped += 1
        i += 1
    var n = Float64(count)
    return WindowStats(
        start, count, clipped, Float64(total) / n, sqrt(Float64(total_sq) / n)
    )


fn flags(w: WindowStats, p: QcParams) -> List[String]:
    var out = List[String]()
    if Float64(w.clipped) / Float64(w.count) > p.max_clip_fraction:
        out.append("clipped")
    if w.rms < p.min_rms:
        out.append("silent")
    if abs(w.mean) > p.max_abs_mean:
        out.append("dc_offset")
    return out^


fn scan(
    ptr: UnsafePointer[Int16, ImmutAnyOrigin], n: Int, window: Int, p: QcParams
) -> List[WindowStats]:
    """Stats for consecutive windows; the last window may be shorter."""
    var out = List[WindowStats](capacity=(n + window - 1) // window)
    var start = 0
    while start < n:
        var count = min(window, n - start)
        out.append(window_stats(ptr, start, count, p.clip_level))
        start += window
    return out^
