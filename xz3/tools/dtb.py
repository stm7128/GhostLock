import struct, sys

FDT_BEGIN_NODE, FDT_END_NODE, FDT_PROP, FDT_NOP, FDT_END = 1, 2, 3, 4, 9


def parse_fdt(b, base=0):
    """Parse a standard FDT blob. Returns list of (path, prop, value)."""
    hdr = struct.unpack('>10I', b[base:base + 40])
    magic, totalsize, off_struct, off_strings = hdr[0], hdr[1], hdr[2], hdr[3]
    if magic != 0xd00dfeed:
        return None
    end = base + totalsize
    o = base + off_struct
    path = []
    out = []

    def u32(x):
        return struct.unpack('>I', b[x:x + 4])[0]

    while o < end:
        tok = u32(o)
        o += 4
        if tok == FDT_BEGIN_NODE:
            e = b.index(b'\0', o)
            nm = b[o:e].decode('utf8', 'replace')
            o = (e + 1 + 3) & ~3
            path.append(nm)
        elif tok == FDT_END_NODE:
            if not path:
                return out
            path.pop()
        elif tok == FDT_PROP:
            ln = u32(o)
            noff = u32(o + 4)
            o += 8
            s = base + off_strings + noff
            e = b.index(b'\0', s)
            prop = b[s:e].decode('utf8', 'replace')
            val = b[o:o + ln]
            o = (o + ln + 3) & ~3
            out.append(('/'.join(path), prop, val))
        elif tok == FDT_NOP:
            continue
        elif tok == FDT_END:
            return out
        else:
            raise ValueError(f'bad token {tok:#x} at {o - 4:#x}')
    return out


def find_all_fdts(d):
    off = 0
    res = []
    while True:
        i = d.find(b'\xd0\x0d\xfe\xed', off)
        if i < 0:
            break
        ts = struct.unpack('>I', d[i + 4:i + 8])[0]
        if 40 <= ts and i + ts <= len(d):
            res.append((i, ts))
        off = i + 4
    return res


if __name__ == '__main__':
    fname = sys.argv[1] if len(sys.argv) > 1 else 'appended.dtb'
    d = open(fname, 'rb').read()
    for i, ts in find_all_fdts(d):
        blob = d[i:i + ts]
        try:
            props = parse_fdt(blob)
        except Exception as ex:
            print(f'FDT@{i:#x} size={ts:#x} PARSE ERROR {ex}')
            continue
        model = next((v.rstrip(b'\0').decode('utf8', 'replace') for p, k, v in props if k == 'model'), None)
        compat = next((v.rstrip(b'\0').decode('utf8', 'replace') for p, k, v in props if k == 'compatible'), None)
        mem = []
        for p, k, v in props:
            if k == 'reg' and p.endswith('/memory') or (k == 'reg' and p == 'memory'):
                vals = struct.unpack('>' + str(len(v) // 4) + 'I', v)
                mem.append([hex(x) for x in vals])
        print(f'FDT@{i:#x} size={ts:#x} model={model!r} compat={compat!r} mem={mem}')
