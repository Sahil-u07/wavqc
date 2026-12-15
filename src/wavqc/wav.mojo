from std.collections import List
from std.os import stat


fn _u16(b: List[UInt8], i: Int) -> Int:
    return Int(b[i]) | (Int(b[i + 1]) << 8)


fn _u32(b: List[UInt8], i: Int) -> Int:
    return _u16(b, i) | (_u16(b, i + 2) << 16)


fn _tag(b: List[UInt8], i: Int) -> String:
    var s = String()
    for k in range(4):
        s += chr(Int(b[i + k]))
    return s


struct Wav(Movable):
    """16-bit PCM mono WAV held in memory. Samples are read in place from `bytes`.
    """

    var bytes: List[UInt8]
    var sample_rate: Int
    var data_offset: Int
    var n_samples: Int

    fn __init__(out self, var bytes: List[UInt8]) raises:
        if (
            len(bytes) < 12
            or _tag(bytes, 0) != "RIFF"
            or _tag(bytes, 8) != "WAVE"
        ):
            raise Error("not a RIFF/WAVE file")
        self.sample_rate = 0
        self.data_offset = -1
        self.n_samples = 0
        var have_fmt = False
        var pos = 12
        # Walk chunks instead of assuming a 44-byte header: some writers add LIST/fact chunks.
        while pos + 8 <= len(bytes):
            var tag = _tag(bytes, pos)
            var size = _u32(bytes, pos + 4)
            var body = pos + 8
            if tag == "fmt ":
                if size < 16 or body + 16 > len(bytes):
                    raise Error("fmt chunk too short")
                if _u16(bytes, body) != 1:
                    raise Error("only PCM (format 1) is supported")
                if _u16(bytes, body + 2) != 1:
                    raise Error("only mono is supported")
                if _u16(bytes, body + 14) != 16:
                    raise Error("only 16-bit samples are supported")
                self.sample_rate = _u32(bytes, body + 4)
                have_fmt = True
            elif tag == "data":
                if not have_fmt:
                    raise Error("data chunk before fmt chunk")
                # Truncated files are common on moorings; keep what is there.
                var avail = min(size, len(bytes) - body)
                self.data_offset = body
                self.n_samples = avail // 2
                break
            pos = body + size + (size & 1)  # chunks are word-aligned
        if self.data_offset < 0:
            raise Error("no data chunk")
        if self.sample_rate <= 0:
            raise Error("invalid sample rate")
        self.bytes = bytes^

    fn samples(self) -> UnsafePointer[Int16, ImmutAnyOrigin]:
        # shortcut: the pointer is only valid while this Wav is alive; return a Span if callers start keeping it.
        return (
            (self.bytes.unsafe_ptr() + self.data_offset)
            .bitcast[Int16]()
            .as_immutable()
            .unsafe_origin_cast[ImmutAnyOrigin]()
        )


fn read_wav(path: String) raises -> Wav:
    # Passing the size reads in one call; without it read_bytes grows its buffer and is ~7x slower.
    var size = Int(stat(path).st_size)
    with open(path, "r") as f:
        return Wav(f.read_bytes(size))
