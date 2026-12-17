// Lector minimo de archivos MPQ (v1/v2) y texturas BLP2 de WoW 3.3.5a.
// Solo lectura. Sirve para sacar fuentes e imagenes del cliente del propio usuario.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.IO.Compression;
using System.Runtime.InteropServices;
using System.Text;

public class MpqArchive : IDisposable
{
    static readonly uint[] Crypt = BuildCrypt();
    static uint[] BuildCrypt()
    {
        var t = new uint[0x500];
        uint seed = 0x00100001;
        for (int i = 0; i < 0x100; i++)
            for (int idx = i, j = 0; j < 5; j++, idx += 0x100)
            {
                seed = (seed * 125 + 3) % 0x2AAAAB; uint a = (seed & 0xFFFF) << 16;
                seed = (seed * 125 + 3) % 0x2AAAAB; uint b = seed & 0xFFFF;
                t[idx] = a | b;
            }
        return t;
    }
    public static uint Hash(string s, uint type)
    {
        uint s1 = 0x7FED7FED, s2 = 0xEEEEEEEE;
        foreach (char c0 in s.ToUpperInvariant())
        {
            uint c = (byte)c0;
            s1 = Crypt[type * 0x100 + c] ^ (s1 + s2);
            s2 = c + s1 + s2 + (s2 << 5) + 3;
        }
        return s1;
    }
    static void Decrypt(uint[] d, uint key)
    {
        uint s2 = 0xEEEEEEEE;
        for (int i = 0; i < d.Length; i++)
        {
            s2 += Crypt[0x400 + (key & 0xFF)];
            uint c = d[i] ^ (key + s2);
            key = ((~key << 0x15) + 0x11111111) | (key >> 0x0B);
            s2 = c + s2 + (s2 << 5) + 3;
            d[i] = c;
        }
    }
    static void DecryptBytes(byte[] b, int len, uint key)
    {
        int n = len / 4; var u = new uint[n];
        Buffer.BlockCopy(b, 0, u, 0, n * 4); Decrypt(u, key); Buffer.BlockCopy(u, 0, b, 0, n * 4);
    }

    struct HashEntry { public uint A, B; public ushort Locale; public uint Block; }
    struct BlockEntry { public long Offset; public uint CSize, FSize, Flags; }

    readonly FileStream fs; readonly BinaryReader br;
    long baseOfs; int sectorSize;
    HashEntry[] hashes; BlockEntry[] blocks;
    public string Path { get; private set; }

    public MpqArchive(string path)
    {
        Path = path;
        fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite);
        br = new BinaryReader(fs);
        for (long p = 0; p < fs.Length; p += 0x200)
        {
            fs.Position = p; uint magic = br.ReadUInt32();
            if (magic == 0x1A51504D) { baseOfs = p; break; }
            if (p > 0x100000) throw new InvalidDataException("No es un MPQ");
        }
        fs.Position = baseOfs + 4;
        uint hdrSize = br.ReadUInt32(); br.ReadUInt32();
        ushort ver = br.ReadUInt16(); sectorSize = 512 << br.ReadUInt16();
        long hOfs = br.ReadUInt32(), bOfs = br.ReadUInt32();
        uint hN = br.ReadUInt32(), bN = br.ReadUInt32();
        long[] hiBlock = null;
        if (ver >= 1 && hdrSize >= 0x2C)
        {
            long hiOfs = br.ReadInt64();
            hOfs |= (long)br.ReadUInt16() << 32; bOfs |= (long)br.ReadUInt16() << 32;
            if (hiOfs != 0)
            {
                fs.Position = baseOfs + hiOfs; hiBlock = new long[bN];
                for (int i = 0; i < bN; i++) hiBlock[i] = br.ReadUInt16();
            }
        }
        var h = ReadTable(hOfs, hN, Hash("(hash table)", 3));
        hashes = new HashEntry[hN];
        for (int i = 0; i < hN; i++)
            hashes[i] = new HashEntry { A = h[i * 4], B = h[i * 4 + 1], Locale = (ushort)(h[i * 4 + 2] & 0xFFFF), Block = h[i * 4 + 3] };
        var b = ReadTable(bOfs, bN, Hash("(block table)", 3));
        blocks = new BlockEntry[bN];
        for (int i = 0; i < bN; i++)
            blocks[i] = new BlockEntry { Offset = b[i * 4] | (hiBlock != null ? hiBlock[i] << 32 : 0), CSize = b[i * 4 + 1], FSize = b[i * 4 + 2], Flags = b[i * 4 + 3] };
    }
    uint[] ReadTable(long ofs, uint n, uint key)
    {
        fs.Position = baseOfs + ofs;
        var raw = br.ReadBytes((int)n * 16); var u = new uint[n * 4];
        Buffer.BlockCopy(raw, 0, u, 0, raw.Length); Decrypt(u, key); return u;
    }

    int Find(string name)
    {
        if (hashes.Length == 0) return -1;
        uint mask = (uint)hashes.Length - 1, i = Hash(name, 0) & mask, a = Hash(name, 1), b = Hash(name, 2);
        int found = -1;
        for (uint n = 0; n < hashes.Length; n++, i = (i + 1) & mask)
        {
            var e = hashes[i];
            if (e.Block == 0xFFFFFFFF) break;
            if (e.A == a && e.B == b && e.Block != 0xFFFFFFFE && e.Block < blocks.Length)
            {
                found = (int)e.Block;
                if (e.Locale == 0) return found;
            }
        }
        return found;
    }
    public bool Contains(string name) { int i = Find(name); return i >= 0 && (blocks[i].Flags & 0x80000000) != 0 && blocks[i].FSize > 0; }

    public byte[] Read(string name)
    {
        int bi = Find(name); if (bi < 0) return null;
        var be = blocks[bi];
        if ((be.Flags & 0x80000000) == 0 || be.FSize == 0) return null;
        bool enc = (be.Flags & 0x10000) != 0, comp = (be.Flags & 0x200) != 0, impl = (be.Flags & 0x100) != 0;
        if (impl) throw new NotSupportedException("Compresion PKWARE no soportada: " + name);
        uint key = 0;
        if (enc)
        {
            string fname = name.Substring(name.LastIndexOf('\\') + 1);
            key = Hash(fname, 3);
            if ((be.Flags & 0x20000) != 0) key = (key + (uint)be.Offset) ^ be.FSize;
        }
        fs.Position = baseOfs + be.Offset;
        var outb = new byte[be.FSize];
        if ((be.Flags & 0x01000000) != 0)
        {
            var d = br.ReadBytes((int)be.CSize);
            if (enc) DecryptBytes(d, d.Length, key);
            var r = comp && be.CSize < be.FSize ? Decompress(d, d.Length, (int)be.FSize) : d;
            Buffer.BlockCopy(r, 0, outb, 0, (int)be.FSize); return outb;
        }
        if (!comp)
        {
            var d = br.ReadBytes((int)be.FSize);
            if (enc) for (int s = 0, o = 0; o < d.Length; s++, o += sectorSize)
                {
                    int len = Math.Min(sectorSize, d.Length - o); var tmp = new byte[len];
                    Buffer.BlockCopy(d, o, tmp, 0, len); DecryptBytes(tmp, len, key + (uint)s); Buffer.BlockCopy(tmp, 0, d, o, len);
                }
            return d;
        }
        int sectors = (int)((be.FSize + sectorSize - 1) / sectorSize);
        var ofsRaw = br.ReadBytes((sectors + 1) * 4); var ofs = new uint[sectors + 1];
        Buffer.BlockCopy(ofsRaw, 0, ofs, 0, ofsRaw.Length);
        if (enc) Decrypt(ofs, key - 1);
        int pos = 0;
        for (int s = 0; s < sectors; s++)
        {
            int want = (int)Math.Min(sectorSize, be.FSize - (uint)pos);
            int clen = (int)(ofs[s + 1] - ofs[s]);
            fs.Position = baseOfs + be.Offset + ofs[s];
            var d = br.ReadBytes(clen);
            if (enc) DecryptBytes(d, clen, key + (uint)s);
            var r = clen < want ? Decompress(d, clen, want) : d;
            Buffer.BlockCopy(r, 0, outb, pos, want); pos += want;
        }
        return outb;
    }

    static byte[] Decompress(byte[] d, int len, int outLen)
    {
        byte mask = d[0];
        if (mask != 0x02) throw new NotSupportedException("Compresion MPQ no soportada: 0x" + mask.ToString("X2"));
        // zlib: 1 byte de mascara + 2 de cabecera zlib, luego deflate
        using (var ms = new MemoryStream(d, 3, len - 3))
        using (var ds = new DeflateStream(ms, CompressionMode.Decompress))
        {
            var o = new byte[outLen]; int p = 0, n;
            while (p < outLen && (n = ds.Read(o, p, outLen - p)) > 0) p += n;
            return o;
        }
    }

    public void Dispose() { br.Dispose(); }
}

public static class Blp
{
    // Devuelve un Bitmap 32bpp ARGB del mip principal de un BLP2
    public static Bitmap Decode(byte[] f)
    {
        if (f == null || f.Length < 148 || Encoding.ASCII.GetString(f, 0, 4) != "BLP2")
            throw new InvalidDataException("No es BLP2");
        byte compression = f[8], alphaDepth = f[9], alphaType = f[10];
        int w = BitConverter.ToInt32(f, 12), h = BitConverter.ToInt32(f, 16);
        int ofs = BitConverter.ToInt32(f, 20), size = BitConverter.ToInt32(f, 84);
        var px = new byte[w * h * 4]; // BGRA
        if (compression == 1)
        {
            int pal = 148;
            for (int i = 0; i < w * h; i++)
            {
                int c = f[ofs + i];
                px[i * 4] = f[pal + c * 4]; px[i * 4 + 1] = f[pal + c * 4 + 1]; px[i * 4 + 2] = f[pal + c * 4 + 2];
                int a = 255, ab = ofs + w * h;
                if (alphaDepth == 1) a = ((f[ab + i / 8] >> (i % 8)) & 1) * 255;
                else if (alphaDepth == 4) a = ((f[ab + i / 2] >> ((i % 2) * 4)) & 0xF) * 17;
                else if (alphaDepth == 8) a = f[ab + i];
                px[i * 4 + 3] = (byte)a;
            }
        }
        else if (compression == 2)
        {
            int fmt = alphaDepth <= 1 ? 1 : (alphaType == 7 ? 5 : 3);
            int bs = fmt == 1 ? 8 : 16, p = ofs;
            for (int by = 0; by < h; by += 4)
                for (int bx = 0; bx < w; bx += 4, p += bs)
                    DecodeBlock(f, p, fmt, alphaDepth, px, bx, by, w, h);
        }
        else if (compression == 3)
            Buffer.BlockCopy(f, ofs, px, 0, Math.Min(size, px.Length));
        else throw new NotSupportedException("BLP compresion " + compression);

        var bmp = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        var bd = bmp.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
        for (int y = 0; y < h; y++) Marshal.Copy(px, y * w * 4, bd.Scan0 + y * bd.Stride, w * 4);
        bmp.UnlockBits(bd);
        return bmp;
    }

    static void DecodeBlock(byte[] f, int p, int fmt, int alphaDepth, byte[] px, int bx, int by, int w, int h)
    {
        var alpha = new byte[16];
        for (int i = 0; i < 16; i++) alpha[i] = 255;
        int cp = p;
        if (fmt == 3)
        {
            for (int i = 0; i < 16; i++) alpha[i] = (byte)(((f[p + i / 2] >> ((i % 2) * 4)) & 0xF) * 17);
            cp = p + 8;
        }
        else if (fmt == 5)
        {
            int a0 = f[p], a1 = f[p + 1]; var a = new int[8]; a[0] = a0; a[1] = a1;
            if (a0 > a1) for (int i = 1; i < 7; i++) a[i + 1] = ((7 - i) * a0 + i * a1) / 7;
            else { for (int i = 1; i < 5; i++) a[i + 1] = ((5 - i) * a0 + i * a1) / 5; a[6] = 0; a[7] = 255; }
            ulong bits = 0; for (int i = 0; i < 6; i++) bits |= (ulong)f[p + 2 + i] << (8 * i);
            for (int i = 0; i < 16; i++) alpha[i] = (byte)a[(bits >> (3 * i)) & 7];
            cp = p + 8;
        }
        int c0 = f[cp] | f[cp + 1] << 8, c1 = f[cp + 2] | f[cp + 3] << 8;
        var col = new int[4, 4];
        Rgb(c0, out col[0, 0], out col[0, 1], out col[0, 2]); col[0, 3] = 255;
        Rgb(c1, out col[1, 0], out col[1, 1], out col[1, 2]); col[1, 3] = 255;
        for (int k = 0; k < 3; k++)
        {
            if (c0 > c1 || fmt != 1)
            {
                col[2, k] = (2 * col[0, k] + col[1, k]) / 3; col[3, k] = (col[0, k] + 2 * col[1, k]) / 3;
            }
            else { col[2, k] = (col[0, k] + col[1, k]) / 2; col[3, k] = 0; }
        }
        col[2, 3] = 255; col[3, 3] = (c0 > c1 || fmt != 1) ? 255 : (alphaDepth == 0 ? 255 : 0);
        uint idx = BitConverter.ToUInt32(f, cp + 4);
        for (int i = 0; i < 16; i++)
        {
            int x = bx + i % 4, y = by + i / 4; if (x >= w || y >= h) continue;
            int c = (int)((idx >> (2 * i)) & 3), o = (y * w + x) * 4;
            px[o] = (byte)col[c, 2]; px[o + 1] = (byte)col[c, 1]; px[o + 2] = (byte)col[c, 0];
            px[o + 3] = (byte)(fmt == 1 ? col[c, 3] : alpha[i]);
        }
    }
    static void Rgb(int c, out int r, out int g, out int b)
    {
        r = (c >> 11 & 31) * 255 / 31; g = (c >> 5 & 63) * 255 / 63; b = (c & 31) * 255 / 31;
    }
}
