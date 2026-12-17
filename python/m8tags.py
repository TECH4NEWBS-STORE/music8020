# Music8020 tag reader: just enough ID3 / FLAC / Ogg (Vorbis, Opus) / MP4 parsing to
# build a library. Pure Python 3.5+ (Sailfish has no mutagen), never raises on bad files.

import base64
import os
import re
import struct

AUDIO_EXTS = (".mp3", ".flac", ".ogg", ".oga", ".opus", ".m4a", ".m4b", ".mp4", ".aac", ".wav")

_FIELDS = ("title", "artist", "album", "albumartist", "track", "disc", "year")


def _num(v):
    m = re.match(r"\s*(\d+)", str(v or ""))
    return int(m.group(1)) if m else 0


def _year(v):
    m = re.search(r"(\d{4})", str(v or ""))
    return int(m.group(1)) if m else 0


# ---------------------------------------------------------------- ID3 / MP3
_ID3_MAP = {
    "TIT2": "title", "TT2": "title", "TPE1": "artist", "TP1": "artist",
    "TALB": "album", "TAL": "album", "TPE2": "albumartist", "TP2": "albumartist",
    "TRCK": "track", "TRK": "track", "TPOS": "disc", "TPA": "disc",
    "TDRC": "year", "TYER": "year", "TYE": "year", "TDOR": "year",
}


def _synchsafe(b):
    return (b[0] << 21) | (b[1] << 14) | (b[2] << 7) | b[3]


def _dec(enc, data):
    try:
        if enc == 0:
            s = data.decode("latin-1")
        elif enc == 1:
            s = data.decode("utf-16")
        elif enc == 2:
            s = data.decode("utf-16-be")
        else:
            s = data.decode("utf-8", "replace")
    except (UnicodeDecodeError, ValueError):
        s = data.decode("latin-1", "replace")
    # multiple values are NUL separated; keep the first
    return s.split("\x00")[0].strip()


def _split_term(enc, data):
    """Split at the first encoding-appropriate NUL terminator -> (head, rest)."""
    if enc in (1, 2):
        i = 0
        while i + 1 < len(data):
            if data[i] == 0 and data[i + 1] == 0:
                return data[:i], data[i + 2:]
            i += 2
        return data, b""
    i = data.find(b"\x00")
    return (data, b"") if i < 0 else (data[:i], data[i + 1:])


def _id3(f, want_pic):
    """Returns (tags, picture_bytes, tag_end_offset)."""
    f.seek(0)
    h = f.read(10)
    if len(h) < 10 or h[:3] != b"ID3":
        return {}, None, 0
    ver, flags = h[3], h[5]
    size = _synchsafe(h[6:10])
    end = 10 + size + (10 if flags & 0x10 else 0)
    data = f.read(size)
    if ver < 4 and flags & 0x80:
        data = data.replace(b"\xff\x00", b"\xff")
    pos = 0
    if flags & 0x40 and ver >= 3:  # extended header
        if len(data) >= 4:
            ext = _synchsafe(data[0:4]) if ver == 4 else struct.unpack(">I", data[0:4])[0] + 4
            pos = ext
    tags, pic, pic_type = {}, None, -1
    idlen, hlen = (3, 6) if ver == 2 else (4, 10)
    while pos + hlen <= len(data):
        fid = data[pos:pos + idlen]
        if not fid.strip(b"\x00"):
            break
        if ver == 2:
            fsize = (data[pos + 3] << 16) | (data[pos + 4] << 8) | data[pos + 5]
            fflags = 0
        elif ver == 4:
            fsize = _synchsafe(data[pos + 4:pos + 8])
            fflags = (data[pos + 8] << 8) | data[pos + 9]
        else:
            fsize = struct.unpack(">I", data[pos + 4:pos + 8])[0]
            fflags = (data[pos + 8] << 8) | data[pos + 9]
        body = data[pos + hlen:pos + hlen + fsize]
        pos += hlen + fsize
        if fsize <= 0:
            break
        try:
            fid = fid.decode("latin-1")
        except ValueError:
            break
        # skip compressed / encrypted frames
        if (ver == 3 and fflags & 0x00c0) or (ver == 4 and fflags & 0x000c):
            continue
        if ver == 4 and fflags & 0x0001 and len(body) >= 4:  # data length indicator
            body = body[4:]
        if ver == 4 and fflags & 0x0002:
            body = body.replace(b"\xff\x00", b"\xff")
        if not body:
            continue
        key = _ID3_MAP.get(fid)
        if key and key not in tags:
            v = _dec(body[0], body[1:])
            if v:
                tags[key] = v
        elif want_pic and fid in ("APIC", "PIC"):
            enc = body[0]
            if fid == "APIC":
                _, rest = _split_term(0, body[1:])
            else:
                rest = body[4:]
            if not rest:
                continue
            ptype = rest[0]
            _, img = _split_term(enc, rest[1:])
            # prefer the front cover (type 3), else the first picture
            if img and (pic is None or (ptype == 3 and pic_type != 3)):
                pic, pic_type = img, ptype
        elif fid in ("TXXX", "TXX") and "albumartist" not in tags:
            desc, val = _split_term(body[0], body[1:])
            d = _dec(body[0], desc + (b"\x00\x00" if body[0] in (1, 2) else b"\x00")).lower()
            if d in ("album artist", "albumartist", "album_artist"):
                v = _dec(body[0], val)
                if v:
                    tags["albumartist"] = v
    return tags, pic, end


def _id3v1(f):
    try:
        f.seek(-128, 2)
        b = f.read(128)
    except OSError:
        return {}
    if len(b) < 128 or b[:3] != b"TAG":
        return {}

    def s(x):
        return x.split(b"\x00")[0].decode("latin-1").strip()
    t = {"title": s(b[3:33]), "artist": s(b[33:63]), "album": s(b[63:93]), "year": s(b[93:97])}
    if b[125] == 0 and b[126]:
        t["track"] = str(b[126])
    return {k: v for k, v in t.items() if v}


_BR = {  # bitrate tables kbps: (mpeg1 L3, mpeg2/2.5 L3)
    1: [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 0],
    2: [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160, 0],
}
_SR = {3: [44100, 48000, 32000], 2: [22050, 24000, 16000], 0: [11025, 12000, 8000]}


def _mp3_duration(f, start, fsize):
    f.seek(start)
    buf = f.read(64 * 1024)
    i = 0
    while i + 4 <= len(buf):
        if buf[i] == 0xFF and (buf[i + 1] & 0xE0) == 0xE0:
            b1, b2, b3 = buf[i + 1], buf[i + 2], buf[i + 3]
            ver = (b1 >> 3) & 3          # 3 = MPEG1, 2 = MPEG2, 0 = MPEG2.5
            layer = (b1 >> 1) & 3        # 1 = Layer III
            bri = b2 >> 4
            sri = (b2 >> 2) & 3
            if ver != 1 and layer == 1 and 0 < bri < 15 and sri < 3:
                sr = _SR[ver][sri]
                br = _BR[1 if ver == 3 else 2][bri] * 1000
                spf = 1152 if ver == 3 else 576
                mono = (b3 >> 6) == 3
                side = (17 if mono else 32) if ver == 3 else (9 if mono else 17)
                x = i + 4 + side
                tag = buf[x:x + 4]
                if tag in (b"Xing", b"Info") and len(buf) >= x + 12:
                    fl = struct.unpack(">I", buf[x + 4:x + 8])[0]
                    if fl & 1:
                        frames = struct.unpack(">I", buf[x + 8:x + 12])[0]
                        return frames * spf / float(sr)
                v = i + 36
                if buf[v:v + 4] == b"VBRI" and len(buf) >= v + 18:
                    frames = struct.unpack(">I", buf[v + 14:v + 18])[0]
                    return frames * spf / float(sr)
                if br:
                    return max(0, fsize - start - i) * 8.0 / br
                return 0
        i += 1
    return 0


def _read_mp3(f, path, want_pic):
    tags, pic, end = _id3(f, want_pic)
    if not tags:
        tags = _id3v1(f)
    fsize = os.path.getsize(path)
    dur = _mp3_duration(f, end, fsize)
    return tags, dur, pic


# ---------------------------------------------------------------- Vorbis comments
_VC_MAP = {"title": "title", "artist": "artist", "album": "album", "albumartist": "albumartist",
           "album artist": "albumartist", "album_artist": "albumartist", "tracknumber": "track",
           "discnumber": "disc", "date": "year", "year": "year", "originaldate": "year"}


def _flac_picture(b):
    try:
        p = 4
        n = struct.unpack(">I", b[p:p + 4])[0]
        p += 4 + n
        n = struct.unpack(">I", b[p:p + 4])[0]
        p += 4 + n + 16
        n = struct.unpack(">I", b[p:p + 4])[0]
        return b[p + 4:p + 4 + n], struct.unpack(">I", b[0:4])[0]
    except (struct.error, IndexError):
        return None, -1


def _vorbis_comments(b, want_pic):
    tags, pic, pic_type = {}, None, -1
    try:
        n = struct.unpack("<I", b[0:4])[0]
        p = 4 + n
        count = struct.unpack("<I", b[p:p + 4])[0]
        p += 4
        for _ in range(min(count, 10000)):
            ln = struct.unpack("<I", b[p:p + 4])[0]
            p += 4
            c = b[p:p + ln]
            p += ln
            k, _, v = c.partition(b"=")
            k = k.decode("ascii", "replace").lower()
            if k in _VC_MAP:
                key = _VC_MAP[k]
                if key not in tags:
                    v = v.decode("utf-8", "replace").strip()
                    if v:
                        tags[key] = v
            elif want_pic and k == "metadata_block_picture":
                try:
                    img, t = _flac_picture(base64.b64decode(v))
                    if img and (pic is None or (t == 3 and pic_type != 3)):
                        pic, pic_type = img, t
                except (ValueError, TypeError):
                    pass
    except (struct.error, IndexError):
        pass
    return tags, pic


def _read_flac(f, path, want_pic):
    f.seek(0)
    head = f.read(4)
    off = 0
    if head[:3] == b"ID3":
        _, _, off = _id3(f, False)
        f.seek(off)
        head = f.read(4)
    if head != b"fLaC":
        return {}, 0, None
    tags, pic, dur, pic_type = {}, None, 0, -1
    while True:
        bh = f.read(4)
        if len(bh) < 4:
            break
        last, btype = bh[0] & 0x80, bh[0] & 0x7F
        ln = (bh[1] << 16) | (bh[2] << 8) | bh[3]
        if btype == 0:
            b = f.read(ln)
            if len(b) >= 18:
                sr = (b[10] << 12) | (b[11] << 4) | (b[12] >> 4)
                total = ((b[13] & 0x0F) << 32) | struct.unpack(">I", b[14:18])[0]
                if sr:
                    dur = total / float(sr)
        elif btype == 4:
            tags, _ = _vorbis_comments(f.read(ln), False)
        elif btype == 6 and want_pic:
            img, t = _flac_picture(f.read(ln))
            if img and (pic is None or (t == 3 and pic_type != 3)):
                pic, pic_type = img, t
        else:
            f.seek(ln, 1)
        if last:
            break
    return tags, dur, pic


# ---------------------------------------------------------------- Ogg
def _ogg_packets(f, want, limit=4 * 1024 * 1024):
    """First `want` packets of the first logical stream."""
    f.seek(0)
    packets, cur, read = [], b"", 0
    while len(packets) < want and read < limit:
        h = f.read(27)
        if len(h) < 27 or h[:4] != b"OggS":
            break
        nseg = h[26]
        lacing = f.read(nseg)
        body = f.read(sum(lacing))
        read += 27 + nseg + len(body)
        p = 0
        for lv in lacing:
            cur += body[p:p + lv]
            p += lv
            if lv < 255:
                packets.append(cur)
                cur = b""
                if len(packets) >= want:
                    break
    return packets


def _ogg_last_granule(f):
    f.seek(0, 2)
    size = f.tell()
    f.seek(max(0, size - 65536))
    buf = f.read()
    i = buf.rfind(b"OggS")
    while i >= 0:
        if i + 14 <= len(buf):
            return struct.unpack("<q", buf[i + 6:i + 14])[0]
        i = buf.rfind(b"OggS", 0, i)
    return 0


def _read_ogg(f, path, want_pic):
    pk = _ogg_packets(f, 2)
    if len(pk) < 2:
        return {}, 0, None
    gran = _ogg_last_granule(f)
    if pk[0][:8] == b"OpusHead":
        pre = struct.unpack("<H", pk[0][10:12])[0]
        dur = max(0, gran - pre) / 48000.0
        tags, pic = _vorbis_comments(pk[1][8:], want_pic) if pk[1][:8] == b"OpusTags" else ({}, None)
    elif pk[0][:7] == b"\x01vorbis":
        sr = struct.unpack("<I", pk[0][12:16])[0]
        dur = gran / float(sr) if sr else 0
        tags, pic = _vorbis_comments(pk[1][7:], want_pic) if pk[1][:7] == b"\x03vorbis" else ({}, None)
    elif pk[0][:5] == b"\x7fFLAC":  # Ogg FLAC
        return {}, 0, None
    else:
        return {}, 0, None
    return tags, dur, pic


# ---------------------------------------------------------------- MP4
_MP4_MAP = {b"\xa9nam": "title", b"\xa9ART": "artist", b"\xa9alb": "album", b"aART": "albumartist",
            b"\xa9day": "year", b"trkn": "track", b"disk": "disc"}


def _atoms(f, start, end):
    pos = start
    while pos + 8 <= end:
        f.seek(pos)
        h = f.read(8)
        if len(h) < 8:
            return
        size, name = struct.unpack(">I", h[:4])[0], h[4:8]
        hdr = 8
        if size == 1:
            size = struct.unpack(">Q", f.read(8))[0]
            hdr = 16
        elif size == 0:
            size = end - pos
        if size < hdr:
            return
        yield name, pos + hdr, pos + size
        pos += size


def _find(f, start, end, name):
    for n, s, e in _atoms(f, start, end):
        if n == name:
            return s, e
    return None


def _read_mp4(f, path, want_pic):
    f.seek(0, 2)
    size = f.tell()
    moov = _find(f, 0, size, b"moov")
    if not moov:
        return {}, 0, None
    tags, pic, dur = {}, None, 0
    mvhd = _find(f, moov[0], moov[1], b"mvhd")
    if mvhd:
        f.seek(mvhd[0])
        b = f.read(32)
        if b[0] == 1:
            ts, d = struct.unpack(">IQ", b[20:32])
        else:
            ts, d = struct.unpack(">II", b[12:20])
        if ts:
            dur = d / float(ts)
    udta = _find(f, moov[0], moov[1], b"udta")
    meta = udta and _find(f, udta[0], udta[1], b"meta")
    ilst = meta and _find(f, meta[0] + 4, meta[1], b"ilst")
    if ilst:
        for name, s, e in _atoms(f, ilst[0], ilst[1]):
            key = _MP4_MAP.get(name)
            if not key and not (want_pic and name == b"covr"):
                continue
            data = _find(f, s, e, b"data")
            if not data:
                continue
            f.seek(data[0])
            b = f.read(min(data[1] - data[0], 16 * 1024 * 1024))
            val = b[8:]
            if name == b"covr":
                if val and pic is None:
                    pic = val
            elif key in ("track", "disc"):
                if len(val) >= 4:
                    tags[key] = str(struct.unpack(">H", val[2:4])[0])
            else:
                v = val.decode("utf-8", "replace").strip()
                if v:
                    tags[key] = v
    return tags, dur, pic


def _read_wav(f, path, want_pic):
    f.seek(0)
    h = f.read(12)
    if h[:4] != b"RIFF" or h[8:12] != b"WAVE":
        return {}, 0, None
    rate = 0
    for _ in range(64):
        ch = f.read(8)
        if len(ch) < 8:
            break
        cid, ln = ch[:4], struct.unpack("<I", ch[4:8])[0]
        if cid == b"fmt ":
            b = f.read(ln)
            rate = struct.unpack("<I", b[8:12])[0]  # byte rate
            continue
        if cid == b"data":
            return {}, (ln / float(rate) if rate else 0), None
        f.seek(ln + (ln & 1), 1)
    return {}, 0, None


_READERS = {".mp3": _read_mp3, ".flac": _read_flac, ".ogg": _read_ogg, ".oga": _read_ogg,
            ".opus": _read_ogg, ".m4a": _read_mp4, ".m4b": _read_mp4, ".mp4": _read_mp4,
            ".aac": _read_mp3, ".wav": _read_wav}


def _sniff(f):
    f.seek(0)
    h = f.read(12)
    if h[:4] == b"fLaC":
        return _read_flac
    if h[:4] == b"OggS":
        return _read_ogg
    if h[4:8] == b"ftyp":
        return _read_mp4
    if h[:4] == b"RIFF":
        return _read_wav
    return _read_mp3


def read(path, want_pic=False):
    """-> (tags dict with every _FIELDS key normalised, duration seconds, picture bytes or None)."""
    ext = os.path.splitext(path)[1].lower()
    tags, dur, pic = {}, 0, None
    try:
        with open(path, "rb") as f:
            fn = _READERS.get(ext, _read_mp3)
            tags, dur, pic = fn(f, path, want_pic)
            if not tags and not dur:  # wrong extension? try by content
                fn2 = _sniff(f)
                if fn2 is not fn:
                    tags, dur, pic = fn2(f, path, want_pic)
    except Exception:  # corrupt / unreadable file: fall back to names only
        pass
    out = {k: (tags.get(k) or "") for k in _FIELDS}
    out["track"] = _num(out["track"])
    out["disc"] = _num(out["disc"]) or 1
    out["year"] = _year(out["year"])
    return out, int(round(dur or 0)), (pic if want_pic else None)


if __name__ == "__main__":
    import sys
    for p in sys.argv[1:]:
        t, d, pic = read(p, True)
        print(p, d, t, "pic=%d" % len(pic) if pic else "")
