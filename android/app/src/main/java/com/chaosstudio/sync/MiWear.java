package com.chaosstudio.sync;

import static com.chaosstudio.sync.MiWire.*;
import java.io.*;
import java.util.Arrays;

/** A single bonded RFCOMM connection. No state or installer survives a reconnect. */
final class MiWear implements AutoCloseable {
    interface Events {
        void update(String stage, MiInstaller.Identity identity, int sent, int total);
    }
    static final class Failure extends IOException {
        Failure(String message) { super(message); }
    }
    private enum Stage { START, PROOF, CONFIRM, DEVICE, READY, CHECK, FACE, MASS, SEND, RESULT, DONE, CLOSED }
    private final OutputStream output;
    private final Events events;
    private final MiSessionKeys keys = new MiSessionKeys();
    private final byte[] owner;
    private Stage stage = Stage.START;
    private int tx, rx, hint, first, sent, acknowledged;
    private int window = 4, mps = MAX;
    private MiInstaller.Identity device;
    private MiInstaller installer;
    private MiInstaller.Blocks blocks;

    MiWear(OutputStream output, byte[] owner, Events events) {
        this.output = output;
        this.owner = owner;
        this.events = events;
    }
    private void change(Stage next) {
        stage = next;
        events.update(next.name(),device,acknowledged,blocks == null ? 0 : blocks.total);
    }
    void run(InputStream input) throws Exception {
        DataInputStream stream = new DataInputStream(new BufferedInputStream(input));
        output.write(new byte[]{-70,-36,-2,0,-64,3,0,0,1,0,-17});
        send(output,2,0,start(1));
        while (true) {
            Frame frame = new Frame(stream);
            synchronized (this) {
                if (stage == Stage.CLOSED || stage == Stage.DONE) return;
                receive(frame);
                if (stage == Stage.DONE) return;
            }
        }
    }
    synchronized void install(MiInstaller selected) throws Exception {
        if (stage != Stage.READY || device == null || !device.eligible())
            throw new Failure("请先核对手环型号和固件");
        installer = selected;
        change(Stage.CHECK);
        request(2,2,EMPTY,true);
    }
    private void request(int type, int id, byte[] body, boolean secure) throws Exception {
        byte[] data = packet(type,id,body);
        write(join(new byte[]{1,(byte)(secure ? 2 : 1)},secure ? keys.protect(data,true) : data));
    }
    private void write(byte[] data) throws IOException {
        check(data.length <= mps);
        send(output,3,tx,data);
        tx = (tx+1)&255;
    }
    private void receive(Frame frame) throws Exception {
        if (frame.kind == 0) throw new Failure("手环请求重传，请重新连接后再试");
        if (frame.kind == 1) {
            if (stage == Stage.SEND) {
                int n = (frame.seq-first-acknowledged+1)&255;
                if (n > 0 && n <= sent-acknowledged) {
                    acknowledged += n;
                    change(acknowledged == blocks.total ? Stage.RESULT : Stage.SEND);
                    fill();
                }
            }
            return;
        }
        byte[] body = frame.body;
        if (frame.kind == 2) {
            check(body.length > 0);
            if (stage != Stage.START || (body[0] != 1 && body[0] != 2))
                throw new Failure("手环已结束本次连接");
            for (int i = 1; i < body.length; ) {
                check(body.length-i >= 3);
                int field = body[i]&255, size = word(body,i+1);
                i += 3;
                check(size <= body.length-i);
                if (field == 2 || field == 3) {
                    check(size == 2);
                    int n = word(body,i);
                    if (field == 2) mps = Math.min(n,mps);
                    else window = Math.min(n,window);
                }
                i += size;
            }
            check(mps >= 128 && window > 0);
            if (body[0] == 1) {
                send(output,2,0,start(2));
                return;
            }
            change(Stage.PROOF);
            request(1,26,keys.challenge(),false);
            return;
        }
        if (frame.seq != rx) {
            if (((frame.seq-rx)&255) < 128) send(output,0,rx,EMPTY);
            else send(output,1,(rx-1)&255,EMPTY);
            return;
        }
        send(output,1,rx,EMPTY);
        rx = (rx+1)&255;
        if (body.length < 2 || body[0] != 1) return;
        boolean auth = stage == Stage.PROOF || stage == Stage.CONFIRM;
        if (stage == Stage.START || body[1] != (auth ? 1 : 2)) return;
        byte[] raw = Arrays.copyOfRange(body,2,body.length);
        Message msg = new Message(auth ? raw : keys.protect(raw,false));
        int type = msg.integer(1,-1), id = msg.integer(2,-1);
        if (auth && type == 1) {
            Message account = msg.nested(3);
            int error = account.integer(3,0);
            if (error != 0) throw new Failure("手环未授权，请确认已绑定小米账号（" + error + "）");
            if (stage == Stage.PROOF && id == 26) {
                byte[] proof = keys.verify(owner,account.nested(31));
                change(Stage.CONFIRM);
                request(1,27,proof,false);
            } else if (stage == Stage.CONFIRM && id == 27) {
                if (account.nested(33).integer(1,0) != 1) throw new Failure("手环未确认本次认证");
                change(Stage.DEVICE);
                request(2,2,EMPTY,true);
            }
        } else if (type == 2 && id == 2 && (stage == Stage.DEVICE || stage == Stage.CHECK)) {
            MiInstaller.Identity identity = new MiInstaller.Identity(msg.nested(4).nested(3));
            if (stage == Stage.DEVICE) {
                device = identity;
                change(Stage.READY);
            } else {
                if (!device.matchesApproved(identity)) throw new Failure("设备或固件已变化，已阻止安装");
                change(Stage.FACE);
                request(4,4,installer.prepareFace(),true);
            }
        } else if (stage == Stage.FACE && type == 4 && id == 4) {
            hint = MiInstaller.acceptFace(msg.nested(6));
            change(Stage.MASS);
            request(22,0,installer.prepareMass(),true);
        } else if (stage == Stage.MASS && type == 22 && id == 0) {
            blocks = installer.new Blocks(msg.nested(24).nested(2),hint,mps);
            first = tx;
            change(Stage.SEND);
            fill();
        } else if ((stage == Stage.SEND || stage == Stage.RESULT) && type == 4 && id == 5) {
            Message receipt = msg.nested(6).nested(7);
            check(MiInstaller.ID.equals(receipt.string(1)));
            int code = receipt.integer(2,-1);
            if (code != 2 && code != 3) throw new Failure("手环安装失败（" + code + "）");
            check(sent == blocks.total);
            acknowledged = sent;
            change(Stage.DONE);
        }
    }
    private void fill() throws IOException {
        while (sent < blocks.total && sent-acknowledged < window) {
            write(blocks.at(++sent));
        }
    }
    @Override public synchronized void close() {
        stage = Stage.CLOSED;
        keys.close();
        Arrays.fill(owner,(byte)0);
        blocks = null;
        installer = null;
        device = null;
    }
}
