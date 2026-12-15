from std.collections import List
from std.testing import TestSuite, assert_equal, assert_raises
from wavqc import Wav


fn _put_u16(mut b: List[UInt8], v: Int):
    b.append(UInt8(v & 0xFF))
    b.append(UInt8((v >> 8) & 0xFF))


fn _put_u32(mut b: List[UInt8], v: Int):
    _put_u16(b, v & 0xFFFF)
    _put_u16(b, (v >> 16) & 0xFFFF)


fn _put_tag(mut b: List[UInt8], t: String):
    for c in t.as_bytes():
        b.append(c)


fn make_wav(
    samples: List[Int],
    rate: Int = 8000,
    channels: Int = 1,
    bits: Int = 16,
    fmt: Int = 1,
    extra_chunk: Bool = False,
    declared_data: Int = -1,
) -> List[UInt8]:
    var b = List[UInt8]()
    _put_tag(b, "RIFF")
    _put_u32(b, 0)  # RIFF size is not checked by the reader
    _put_tag(b, "WAVE")
    _put_tag(b, "fmt ")
    _put_u32(b, 16)
    _put_u16(b, fmt)
    _put_u16(b, channels)
    _put_u32(b, rate)
    _put_u32(b, rate * channels * bits // 8)
    _put_u16(b, channels * bits // 8)
    _put_u16(b, bits)
    if extra_chunk:
        # Odd-sized chunk, so the reader must skip the pad byte.
        _put_tag(b, "LIST")
        _put_u32(b, 3)
        _put_tag(b, "abc")
        b.append(0)
    _put_tag(b, "data")
    _put_u32(b, declared_data if declared_data >= 0 else 2 * len(samples))
    for s in samples:
        _put_u16(b, s & 0xFFFF)
    return b^


fn _some() -> List[Int]:
    return [0, 1, -1, 32767, -32768, 1234]


def test_reads_header_and_samples() raises:
    var w = Wav(make_wav(_some(), rate=16384))
    assert_equal(w.sample_rate, 16384)
    assert_equal(w.n_samples, 6)
    assert_equal(w.data_offset, 44)
    var p = w.samples()
    var expect = _some()
    for i in range(len(expect)):
        assert_equal(Int(p[i]), expect[i])


def test_skips_extra_chunk_with_padding() raises:
    var w = Wav(make_wav(_some(), extra_chunk=True))
    assert_equal(w.n_samples, 6)
    assert_equal(Int(w.samples()[3]), 32767)


def test_truncated_data_keeps_what_is_there() raises:
    var w = Wav(make_wav(_some(), declared_data=1000))
    assert_equal(w.n_samples, 6)


def test_rejects_non_wav() raises:
    var b: List[UInt8] = [1, 2, 3]
    with assert_raises(contains="not a RIFF/WAVE"):
        _ = Wav(b^)


def test_rejects_stereo_8bit_and_float() raises:
    with assert_raises(contains="mono"):
        _ = Wav(make_wav(_some(), channels=2))
    with assert_raises(contains="16-bit"):
        _ = Wav(make_wav(_some(), bits=8))
    with assert_raises(contains="PCM"):
        _ = Wav(make_wav(_some(), fmt=3))


def test_rejects_missing_data_chunk() raises:
    var b = make_wav(_some())
    b.shrink(36)  # cut right before the data chunk
    with assert_raises(contains="no data chunk"):
        _ = Wav(b^)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
