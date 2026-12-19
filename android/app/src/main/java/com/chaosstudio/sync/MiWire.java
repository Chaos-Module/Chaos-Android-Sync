package com.chaosstudio.sync;

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;

/** Bounded Mi Wear v2 serial records and the subset of protobuf used by the installer. */
final class MiWire {
    private MiWire() {}
    static final int MAX = 64512;
    static final byte[] EMPTY = new byte[0];
    static void check(boolean valid) throws IOException {
        if (!valid) throw new IOException("小米服务返回的数据不完整或格式不符");
    }
    static byte[] join(byte[]... items) {
        int size = 0;
        for (byte[] item : items) size += item.length;
        byte[] bytes = new byte[size];
        int pos = 0;
        for (byte[] item : items) {
            System.arraycopy(item, 0, bytes, pos, item.length);
            pos += item.length;
        }
        return bytes;
    }
    static byte[] le16(int n) { return new byte[]{(byte)n,(byte)(n >>> 8)}; }
    static byte[] le32(int n) { return join(le16(n),le16(n >>> 16)); }
    static int word(byte[] b, int p) {
        return (b[p] & 255) | ((b[p+1] & 255) << 8);
    }
    static int crc(byte[] b) {
        int crc = 0;
        for (byte value : b) {
            crc ^= value & 255;
            for (int i = 0; i < 8; i++)
                crc = (crc >>> 1) ^ ((crc & 1) == 0 ? 0 : 0xa001);
        }
        return crc;
    }
    static void send(OutputStream stream, int kind, int number, byte[] body) throws IOException {
        check(body.length <= MAX);
        stream.write(join(new byte[]{-91,-91,(byte)kind,(byte)number},
                le16(body.length),le16(crc(body)),body));
        stream.flush();
    }
    static final class Frame {
        final int kind, seq;
        final byte[] body;
        Frame(DataInputStream stream) throws IOException {
            int sync = 0;
            for (int scanned = 0; scanned < 512 && sync < 2; scanned++)
                sync = stream.readUnsignedByte() == 0xa5 ? sync + 1 : 0;
            check(sync == 2);
            int type = stream.readUnsignedByte();
            kind = type & 15;
            seq = stream.readUnsignedByte();
            int size = Short.toUnsignedInt(Short.reverseBytes(stream.readShort()));
            int checksum = Short.toUnsignedInt(Short.reverseBytes(stream.readShort()));
            check((type & ~0x13) == 0 && size <= MAX);
            body = new byte[size];
            stream.readFully(body);
            check(checksum == crc(body));
        }
    }
    static byte[] start(int command) {
        return join(new byte[]{(byte)command,1,3,0,1,0,0,2,2,0}, le16(MAX),
                new byte[]{3,2,0,32,0,4,2,0}, le16(10000));
    }
    private static byte[] varint(int value) {
        ByteArrayOutputStream out = new ByteArrayOutputStream(5);
        while ((value & ~127) != 0) {
            out.write(value | 128);
            value >>>= 7;
        }
        out.write(value);
        return out.toByteArray();
    }
    static byte[] number(int tag, int n) { return join(varint(tag << 3), varint(n)); }
    static byte[] bytes(int tag, byte[] raw) {
        return join(varint((tag << 3) | 2), varint(raw.length), raw);
    }
    static byte[] text(int tag, String value) {
        return bytes(tag,value.getBytes(StandardCharsets.UTF_8));
    }
    static byte[] packet(int type, int id, byte[] envelope) {
        return join(number(1,type),number(2,id),envelope);
    }
    static final class Message {
        final byte[] raw;
        private int pos;
        Message(byte[] data) { raw = data; }

        private long read() throws IOException {
            long value = 0;
            for (int shift = 0; shift <= 63; shift += 7) {
                check(pos < raw.length);
                int n = raw[pos++] & 255;
                check(shift != 63 || n <= 1);
                value |= (long)(n & 127) << shift;
                if (n < 128) return value;
            }
            throw new IOException("小米服务数据溢出");
        }
        // Search the entire message so ambiguous duplicates cannot change identity.
        private Object field(int tag, int expected) throws IOException {
            pos = 0;
            Object answer = null;
            while (pos < raw.length) {
                long key = read();
                check(key >= 8 && key <= 0xffffffffL);
                int type = (int)key & 7;
                boolean wanted = (key >>> 3) == tag;
                if (wanted) check(type == expected && answer == null);
                if (type == 0) {
                    long n = read();
                    if (wanted) {
                        check(n >= 0 && n <= Integer.MAX_VALUE);
                        answer = (int)n;
                    }
                } else {
                    check(type == 1 || type == 2 || type == 5);
                    long size = type == 2 ? read() : (type == 5 ? 4 : 8);
                    check(size >= 0 && size <= raw.length - pos);
                    if (wanted) answer = Arrays.copyOfRange(raw,pos,pos+(int)size);
                    pos += (int)size;
                }
            }
            return answer;
        }
        int integer(int tag, int missing) throws IOException {
            Integer n = (Integer)field(tag,0);
            return n == null ? missing : n;
        }
        byte[] optional(int tag) throws IOException { return (byte[])field(tag,2); }
        byte[] required(int tag) throws IOException {
            byte[] b = optional(tag);
            check(b != null);
            return b;
        }
        Message nested(int tag) throws IOException { return new Message(required(tag)); }
        String string(int tag) throws IOException {
            byte[] b = optional(tag);
            if (b == null) return "";
            check(b.length <= 128);
            for (byte v : b) check((v & 255) >= 32 && v != 127);
            return new String(b,StandardCharsets.UTF_8);
        }
    }
}
