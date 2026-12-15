from std.collections import List
from std.math import sqrt
from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_true,
)
from wavqc import QcParams, WindowStats, flags, scan, window_stats


fn _ptr(xs: List[Int16]) -> UnsafePointer[Int16, ImmutAnyOrigin]:
    return xs.unsafe_ptr().as_immutable().unsafe_origin_cast[ImmutAnyOrigin]()


fn _distinct(n: Int) -> List[Int16]:
    # A different value at every index, so reading the wrong index changes the result.
    var xs = List[Int16](capacity=n)
    for i in range(n):
        xs.append(Int16((i * 7919) % 6000 - 3000))
    return xs^


def test_window_stats_matches_scalar_loop() raises:
    # 37 = two SIMD chunks of 16 plus a tail of 5.
    var xs = _distinct(37)
    xs[3] = 32767
    xs[35] = -32768
    var w = window_stats(_ptr(xs), 0, 37, 32767)
    var s = 0
    var sq = 0
    var clip = 0
    for x in xs:
        var v = Int(x)
        s += v
        sq += v * v
        if abs(v) >= 32767:
            clip += 1
    assert_equal(w.clipped, clip)
    assert_equal(clip, 2)
    assert_almost_equal(w.mean, Float64(s) / 37.0)
    assert_almost_equal(w.rms, sqrt(Float64(sq) / 37.0))
    _ = xs^


def test_window_start_offset_is_respected() raises:
    var xs = _distinct(40)
    var a = window_stats(_ptr(xs), 8, 21, 32767)
    var s = 0
    for i in range(8, 29):
        s += Int(xs[i])
    assert_almost_equal(a.mean, Float64(s) / 21.0)
    _ = xs^


def test_scan_splits_windows_with_short_tail() raises:
    var xs = _distinct(50)
    var ws = scan(_ptr(xs), 50, 16, QcParams.defaults())
    assert_equal(len(ws), 4)
    assert_equal(ws[3].start, 48)
    assert_equal(ws[3].count, 2)
    _ = xs^


def test_flags() raises:
    var p = QcParams.defaults()
    assert_equal(len(flags(WindowStats(0, 1000, 0, 0.0, 300.0), p)), 0)
    var silent = flags(WindowStats(0, 1000, 0, 0.0, 0.0), p)
    assert_true(len(silent) == 1 and silent[0] == "silent")
    var dc = flags(WindowStats(0, 1000, 0, 5000.0, 5000.0), p)
    assert_true(len(dc) == 1 and dc[0] == "dc_offset")
    # 1 of 1000 is exactly the limit, 2 is over it.
    assert_equal(len(flags(WindowStats(0, 1000, 1, 0.0, 300.0), p)), 0)
    var clipped = flags(WindowStats(0, 1000, 2, 0.0, 300.0), p)
    assert_true(len(clipped) == 1 and clipped[0] == "clipped")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
