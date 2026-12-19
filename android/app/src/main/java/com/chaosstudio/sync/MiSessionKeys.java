package com.chaosstudio.sync;

import static com.chaosstudio.sync.MiWire.*;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.security.*;
import java.util.Arrays;
import javax.crypto.*;
import javax.crypto.spec.*;
import org.bouncycastle.crypto.InvalidCipherTextException;
import org.bouncycastle.crypto.engines.AESEngine;
import org.bouncycastle.crypto.modes.CCMBlockCipher;
import org.bouncycastle.crypto.params.*;

/** Single connection, existing owner key only. No cloud credentials or key storage. */
final class MiSessionKeys implements AutoCloseable {
    private final byte[] challenge = new byte[16];
    private final byte[] rx = new byte[16], tx = new byte[16];

    byte[] challenge() {
        new SecureRandom().nextBytes(challenge);
        return bytes(3,bytes(30,bytes(1,challenge)));
    }
    private static byte[] mac(byte[] key, byte[] data) throws GeneralSecurityException {
        Mac mac = Mac.getInstance("HmacSHA256");
        mac.init(new SecretKeySpec(key,"HmacSHA256"));
        return mac.doFinal(data);
    }
    byte[] verify(byte[] owner, Message proof) throws IOException, GeneralSecurityException {
        byte[] peer = proof.required(1), signature = proof.required(2);
        check(owner.length == 16 && peer.length == 16 && signature.length == 32);
        byte[] material = new byte[64];
        byte[] salt = join(challenge,peer);
        try {
            // MiWear's KDF is HMAC-SHA256 based. It is HKDF-shaped, but its
            // extract key is phoneNonce || deviceNonce and its expand input
            // is the literal tag plus a one-byte counter.
            byte[] hmacKey = mac(salt,owner);
            byte[] previous = new byte[0];
            int offset = 0;
            for (int counter = 1; counter <= 3 && offset < material.length; counter++) {
                previous = mac(hmacKey,join(previous,"miwear-auth".getBytes(StandardCharsets.US_ASCII),new byte[]{(byte)counter}));
                int count = Math.min(previous.length,material.length-offset);
                System.arraycopy(previous,0,material,offset,count);
                offset += count;
            }
            Arrays.fill(hmacKey,(byte)0);
            Arrays.fill(previous,(byte)0);
            System.arraycopy(material,0,rx,0,16);
            if (!MessageDigest.isEqual(signature,mac(rx,join(peer,challenge))))
                throw new SecurityException("AuthKey 与手环不匹配");
            System.arraycopy(material,16,tx,0,16);
            byte[] nonce = new byte[12];
            System.arraycopy(material,36,nonce,0,4);
            byte[] companion = join(number(1,0),text(3,"Chaos Sync"),number(4,0));
            var cipher = CCMBlockCipher.newInstance(AESEngine.newInstance());
            cipher.init(true,new AEADParameters(new KeyParameter(tx),32,nonce));
            byte[] sealed = new byte[cipher.getOutputSize(companion.length)];
            int off = cipher.processBytes(companion,0,companion.length,sealed,0);
            cipher.doFinal(sealed,off);
            return bytes(3,bytes(32,join(bytes(1,mac(tx,salt)),bytes(2,sealed))));
        } catch (InvalidCipherTextException e) {
            throw new GeneralSecurityException("认证失败");
        } finally {
            Arrays.fill(material,(byte)0);
            Arrays.fill(owner,(byte)0);
        }
    }

    byte[] protect(byte[] packet, boolean outbound) throws GeneralSecurityException {
        byte[] key = outbound ? tx : rx;
        Cipher cipher = Cipher.getInstance("AES/CTR/NoPadding");
        cipher.init(outbound ? Cipher.ENCRYPT_MODE : Cipher.DECRYPT_MODE,
                new SecretKeySpec(key,"AES"),new IvParameterSpec(key));
        return cipher.doFinal(packet);
    }
    @Override public void close() {
        Arrays.fill(challenge,(byte)0);
        Arrays.fill(rx,(byte)0);
        Arrays.fill(tx,(byte)0);
    }
}
