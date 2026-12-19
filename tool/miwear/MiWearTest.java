package com.chaosstudio.sync;

import static com.chaosstudio.sync.MiWire.*;
import java.io.*;
import java.nio.file.*;
import java.security.MessageDigest;
import java.util.*;
import java.util.concurrent.*;
import javax.crypto.*;
import javax.crypto.spec.*;

/** Host-only synthetic paired peer. No account or production keys. */
public final class MiWearTest {
    static byte[] mac(byte[] key, byte[] data) throws Exception {
        Mac h = Mac.getInstance("HmacSHA256");
        h.init(new SecretKeySpec(key,"HmacSHA256"));
        return h.doFinal(data);
    }
    static byte[] crypt(byte[] key, byte[] data) throws Exception {
        Cipher c = Cipher.getInstance("AES/CTR/NoPadding");
        c.init(Cipher.ENCRYPT_MODE,new SecretKeySpec(key,"AES"),new IvParameterSpec(key));
        return c.doFinal(data);
    }
    static byte[] kdf(byte[] key, byte[] phone, byte[] watch) throws Exception {
        byte[] hmacKey = mac(join(phone,watch),key);
        byte[] out = new byte[64], previous = new byte[0];
        int offset = 0;
        for (int counter=1; counter<=3 && offset<out.length; counter++) {
            previous = mac(hmacKey,join(previous,"miwear-auth".getBytes(),new byte[]{(byte)counter}));
            int count = Math.min(previous.length,out.length-offset);
            System.arraycopy(previous,0,out,offset,count);
            offset += count;
        }
        return out;
    }
    static byte[] identity(String serial, String fw, String model, String product) {
        return join(text(1,serial),text(2,fw),text(4,model),text(5,product));
    }
    static final byte[] valid = identity("fixture","3.101.043","M2551B1","miwear.watch.p67cn");
    static void rejected(byte[] data) throws IOException {
        check(!new MiInstaller.Identity(new Message(data)).eligible());
    }
    static MiInstaller load(String edition) throws Exception {
        byte[] file = Files.readAllBytes(Path.of("android/app/src/main/assets/chaos/chaos-"+edition+".bin"));
        String sha = HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(file));
        MiInstaller pkg = new MiInstaller(edition,file,sha);
        byte[] corrupt = file.clone();
        corrupt[corrupt.length-1] ^= 1;
        try { new MiInstaller(edition,corrupt,sha); throw new AssertionError(); }
        catch (IOException ok) {}
        return pkg;
    }
    static void exchange(String mode, MiInstaller pkg) throws Exception {
        PipedInputStream phone = new PipedInputStream(131072);
        PipedInputStream watch = new PipedInputStream(131072);
        DataInputStream in = new DataInputStream(watch);
        OutputStream writer = new PipedOutputStream(phone);
        byte[] owner = new byte[16];
        Arrays.fill(owner,(byte)9);
        byte[] fixture = owner.clone();
        List<String> events = new CopyOnWriteArrayList<>();
        CountDownLatch ready = new CountDownLatch(1);
        MiWear client = new MiWear(new PipedOutputStream(watch),owner,(state,id,done,total) -> {
            events.add(state);
            if (state.equals("READY")) ready.countDown();
        });
        FutureTask<Void> worker = new FutureTask<>(() -> {
            try (client) { client.run(phone); }
            return null;
        });
        Thread thread = new Thread(worker);
        thread.setDaemon(true);
        thread.start();
        try {
            check(in.readNBytes(11).length==11 && new Frame(in).kind==2);
            send(writer,2,0,start(2));
            Frame challenge = new Frame(in);
            Message app = new Message(Arrays.copyOfRange(challenge.body,2,challenge.body.length));
            byte[] nonce = app.nested(3).nested(30).required(1);
            byte[] peer = new byte[16];
            Arrays.fill(peer,(byte)42);
            byte[] secrets = kdf(fixture,nonce,peer);
            byte[] rx = Arrays.copyOf(secrets,16), tx = Arrays.copyOfRange(secrets,16,32);
            byte[] signature = mac(rx,join(peer,nonce));
            if (mode.equals("wrongKey")) signature[0] ^= 1;
            send(writer,3,0,join(new byte[]{1,1},packet(1,26,bytes(3,bytes(31,join(bytes(1,peer),bytes(2,signature)))))));
            check(new Frame(in).kind==1);
            if (mode.equals("wrongKey")) {
                expectRefusal(worker,SecurityException.class);
                check(!events.contains("READY")); return;
            }
            Frame proof = new Frame(in);
            Message answer = new Message(Arrays.copyOfRange(proof.body,2,proof.body.length));
            check(Arrays.equals(answer.nested(3).nested(32).required(1),mac(tx,join(nonce,peer))));
            check(Arrays.equals(owner,new byte[16]));
            send(writer,3,1,join(new byte[]{1,1},packet(1,27,bytes(3,bytes(33,number(1,1))))));
            check(new Frame(in).kind==1);
            check(Arrays.equals(new Frame(in).body,join(new byte[]{1,2},crypt(tx,packet(2,2,EMPTY)))));
            for (int i=0;i<2;i++) {
                byte[] id = i==1 && mode.equals("swapped")
                        ? identity("other","3.101.043","M2551B1","miwear.watch.p67cn") : valid;
                send(writer,3,2+i,join(new byte[]{1,2},crypt(rx,packet(2,2,bytes(4,bytes(3,id))))));
                check(new Frame(in).kind==1);
                if (i==0) {
                    check(ready.await(3,TimeUnit.SECONDS));
                    client.install(pkg);
                    check(new Frame(in).kind==3);
                }
            }
            if (mode.equals("swapped")) {
                expectRefusal(worker,MiWear.Failure.class);
                check(!events.contains("FACE")); return;
            }
            check(Arrays.equals(new Frame(in).body,join(new byte[]{1,2},crypt(tx,packet(4,4,pkg.prepareFace())))));
            send(writer,3,4,join(new byte[]{1,2},crypt(rx,packet(4,4,bytes(6,number(5,0))))));
            check(new Frame(in).kind==1);
            check(Arrays.equals(new Frame(in).body,join(new byte[]{1,2},crypt(tx,packet(22,0,pkg.prepareMass())))));
            byte[] ok = join(bytes(1,pkg.dataId),number(2,0),number(5,3072));
            send(writer,3,5,join(new byte[]{1,2},crypt(rx,packet(22,0,bytes(24,bytes(2,ok))))));
            check(new Frame(in).kind==1);
            ByteArrayOutputStream data = new ByteArrayOutputStream();
            for (int i=1;;i++) {
                Frame fragment = new Frame(in);
                check(fragment.body[0]==2 && fragment.body[1]==1 && word(fragment.body,4)==i);
                data.write(fragment.body,6,fragment.body.length-6);
                boolean last = word(fragment.body,2)==i;
                if (i%4==0 || last) send(writer,1,fragment.seq,EMPTY);
                if (last) break;
            }
            byte[] blob = data.toByteArray();
            check(Arrays.equals(pkg.image,Arrays.copyOfRange(blob,22,blob.length-4)));
            java.util.zip.CRC32 sum = new java.util.zip.CRC32();
            sum.update(blob,0,blob.length-4);
            check(Arrays.equals(le32((int)sum.getValue()),Arrays.copyOfRange(blob,blob.length-4,blob.length)));
            check(!events.contains("DONE"));
            byte[] receipt = join(text(1,MiInstaller.ID),number(2,mode.equals("fail") ? 1 : 2));
            send(writer,3,6,join(new byte[]{1,2},crypt(rx,packet(4,5,bytes(6,bytes(7,receipt))))));
            if (mode.equals("fail")) {
                expectRefusal(worker,MiWear.Failure.class); check(!events.contains("DONE"));
            } else {
                worker.get(5,TimeUnit.SECONDS);
                check(events.contains("DONE"));
            }
        } finally {
            phone.close(); watch.close(); writer.close();
        }
    }
    static void expectRefusal(FutureTask<Void> task, Class<?> cause) throws Exception {
        try { task.get(3,TimeUnit.SECONDS); throw new AssertionError(); }
        catch (ExecutionException e) { if (!cause.isInstance(e.getCause())) throw e; }
    }
    public static void main(String[] args) throws Exception {
        check(crc("123456789".getBytes())==0xbb3d);
        rejected(identity("x","3.101.043","M2552B1","miwear.watch.p67cn"));
        rejected(identity("x","4.103.053","M2551B1","miwear.watch.p67cn"));
        rejected(identity("x","3.101.0430","M2551B1","miwear.watch.p67cn"));
        rejected(identity("","3.101.043","M2551B1","miwear.watch.p67cn"));
        rejected(identity("x","3.101.043","M2551B1",""));
        try { new Message(join(valid,text(4,"other"))).string(4); throw new AssertionError(); }
        catch(IOException ok) {}
        MiInstaller small=load("little");
        for (String mode : List.of("wrongKey","swapped","fail","ok")) exchange(mode,small);
        exchange("ok",load("full"));
        System.out.println("MiWear: signed bundle inputs, authentication, target gate, wrapped ACKs, Full/Little and explicit receipt passed");
    }
}
