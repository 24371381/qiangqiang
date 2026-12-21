package app.qiangqiang.qiangqiang;

import java.io.BufferedInputStream;
import java.io.BufferedOutputStream;
import java.io.DataInputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.RandomAccessFile;
import org.apache.commons.compress.compressors.bzip2.BZip2CompressorInputStream;

/** Streaming BSDIFF40 decoder. Never modifies the installed APK. */
public final class Bsdiff {
    private Bsdiff() {}

    private static void require(boolean ok) throws IOException {
        if (!ok) throw new IOException("Invalid BSDIFF40 patch");
    }

    // BSDIFF40 uses little-endian sign-magnitude integers.
    private static long number(DataInputStream input) throws IOException {
        long n = Long.reverseBytes(input.readLong());
        long value = n & Long.MAX_VALUE;
        require(value <= Integer.MAX_VALUE);
        return n < 0 ? -value : value;
    }

    private static DataInputStream block(File patch, long offset) throws IOException {
        FileInputStream raw = new FileInputStream(patch);
        try {
            raw.getChannel().position(offset);
            InputStream bz = new BZip2CompressorInputStream(new BufferedInputStream(raw));
            return new DataInputStream(new BufferedInputStream(bz));
        } catch (IOException | RuntimeException e) {
            raw.close();
            throw e;
        }
    }

    public static void apply(File source, File patch, File output, long targetSize) throws IOException {
        long controls, diffs;
        try (DataInputStream header = new DataInputStream(new FileInputStream(patch))) {
            require(header.readLong() == 0x4253444946463430L);
            controls = number(header);
            diffs = number(header);
            require(controls > 0 && diffs > 0 && 32 + controls + diffs < patch.length());
            require(targetSize > 0 && targetSize <= 512L * 1024 * 1024 && number(header) == targetSize);
        }
        try (RandomAccessFile old = new RandomAccessFile(source, "r");
             DataInputStream ctrl = block(patch, 32);
             DataInputStream diff = block(patch, 32 + controls);
             DataInputStream extra = block(patch, 32 + controls + diffs);
             BufferedOutputStream out = new BufferedOutputStream(new FileOutputStream(output))) {
            long pos = 0, written = 0, length = old.length();
            byte[] buf = new byte[65536], base = new byte[buf.length];
            for (int i = 0; written < targetSize; i++) {
                require(i < 2000000 && !Thread.currentThread().isInterrupted());
                long add = number(ctrl), copy = number(ctrl), seek = number(ctrl);
                require(add >= 0 && copy >= 0 && add + copy <= targetSize - written);
                require(add + copy > 0 || seek != 0);
                written += add + copy;
                while (add > 0) {
                    int n = (int)Math.min(add, buf.length);
                    diff.readFully(buf, 0, n);
                    long first = Math.max(pos, 0), end = Math.min(pos + n, length);
                    if (end > first) {
                        old.seek(first);
                        int count = (int)(end - first);
                        old.readFully(base, 0, count);
                        for (int k=0; k<count; k++) buf[(int)(first-pos)+k] += base[k];
                    }
                    out.write(buf, 0, n);
                    pos += n;
                    add -= n;
                }
                while (copy > 0) {
                    int n = (int)Math.min(copy, buf.length);
                    extra.readFully(buf, 0, n);
                    out.write(buf, 0, n);
                    copy -= n;
                }
                pos += seek;
            }
        }
    }
}
