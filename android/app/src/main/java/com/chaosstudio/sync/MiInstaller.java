package com.chaosstudio.sync;

import static com.chaosstudio.sync.MiWire.*;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.security.*;
import java.util.Arrays;
import java.util.zip.CRC32;

/** Only the two packaged, build-approved watchfaces can enter the sender. */
final class MiInstaller {
    static final String TARGET = "p67-3.101.043", ID = "979820260926";
    static final String AP = "519307675665e4866d722a8119a98589c397b614ac3294cb87bfc86de45756ec";
    final byte[] image, dataId;
    private final int version;

    MiInstaller(String edition, byte[] raw, String digest) throws Exception {
        check(edition.equals("little") || edition.equals("full"));
        check(raw.length >= 256 && raw.length <= 8*1024*1024);
        StringBuilder sha = new StringBuilder();
        for (byte b : MessageDigest.getInstance("SHA-256").digest(raw))
            sha.append(Integer.toHexString((b & 255)+256).substring(1));
        String title = "Chaos " + (edition.equals("full") ? "Full " : "Little ") + TARGET;
        if (!digest.contentEquals(sha) || word(raw,0) != 0xa55a || word(raw,2) != 0x1234 ||
                !matches(raw,40,ID) || !matches(raw,104,title))
            throw new IOException("安装器校验失败");
        version = word(raw,4) | (word(raw,6) << 16);
        check(version > 0);
        image = raw;
        // The watch requires an MD5 content identifier for MASS, never used for trust.
        dataId = MessageDigest.getInstance("MD5").digest(raw);
    }
    private static boolean matches(byte[] raw, int pos, String text) {
        return raw[pos+text.length()] == 0 &&
                text.equals(new String(raw,pos,text.length(),StandardCharsets.US_ASCII));
    }

    static final class Identity {
        private final String serial;
        final String model, product, firmware;
        Identity(Message device) throws IOException {
            serial = device.string(1);
            firmware = device.string(2);
            model = device.string(4);
            product = device.string(5);
        }
        private boolean specific(String s) {
            return s.equals("M2551B1") || s.equals("miwear.watch.p67cn") || s.equals("p67cn");
        }
        boolean eligible() {
            return !serial.trim().isEmpty() && !model.equals(product)
                    && (specific(model) || specific(product))
                    && (specific(model) || model.equals("p67"))
                    && (specific(product) || product.equals("p67"))
                    && (firmware.equals("3.101.043") || firmware.equals("CONBINE_LTALM078_T3.101.043_08041658"));
        }
        boolean matchesApproved(Identity fresh) {
            return eligible() && fresh.eligible() && serial.equals(fresh.serial) && model.equals(fresh.model)
                    && firmware.equals(fresh.firmware) && product.equals(fresh.product);
        }
    }

    byte[] prepareFace() {
        return bytes(6,bytes(6,join(text(1,ID),number(2,image.length),number(3,version))));
    }
    byte[] prepareMass() {
        return bytes(24,bytes(1,join(number(1,16),bytes(2,dataId),number(3,image.length))));
    }
    static void ready(int status) throws IOException {
        if (status != 0) throw new IOException("手环拒绝安装，请检查空间和安装器版本（" + status + "）");
    }
    static int acceptFace(Message face) throws IOException {
        byte[] reply = face.optional(9);
        if (reply == null) {
            ready(face.integer(5,-1));
            return 4096;
        }
        Message info = new Message(reply);
        check(ID.equals(info.string(1)) && info.integer(3,0) == 0);
        ready(info.integer(2,-1));
        return info.integer(4,4096);
    }

    final class Blocks {
        private final byte[] payload;
        private final int stride;
        final int total;
        Blocks(Message response, int hint, int mps) throws IOException {
            check(Arrays.equals(response.required(1),dataId) && response.integer(3,0) == 0);
            ready(response.integer(2,-1));
            int offset = response.integer(4,0);
            check(offset < image.length);
            int slice = response.integer(5,0);
            if (slice == 0) slice = hint == 0 ? 4096 : hint;
            check(slice > 6 && slice <= MAX);
            stride = Math.min(slice,mps)-6;
            int remaining = image.length-offset;
            check(stride > 0);
            total = (remaining+26+stride-1)/stride;
            check(total > 0 && total <= 65535);
            payload = new byte[remaining+26];
            payload[1] = 16;
            System.arraycopy(dataId,0,payload,2,16);
            System.arraycopy(le32(remaining),0,payload,18,4);
            System.arraycopy(image,offset,payload,22,remaining);
            CRC32 sum = new CRC32();
            sum.update(payload,0,remaining+22);
            System.arraycopy(le32((int)sum.getValue()),0,payload,22+remaining,4);
        }
        byte[] at(int index) throws IOException {
            check(index > 0 && index <= total);
            int pos = (index-1)*stride;
            return join(new byte[]{2,1},le16(total),le16(index),
                    Arrays.copyOfRange(payload,pos,Math.min(payload.length,pos+stride)));
        }
    }
}
