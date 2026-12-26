package com.vireen.whisper.agent;

import android.net.LocalSocket;
import android.os.SystemClock;

import java.io.FilterInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;

/**
 * A stream's input connection that remembers when something last came in, for
 * the upstream ControlChannel, which only takes a LocalSocket and has no hook
 * of its own. Only its two streams are used; the real socket is closed by its
 * owner.
 */
final class WatchedInputSocket extends LocalSocket {

    private final LocalSocket socket;
    private volatile long lastInput;

    WatchedInputSocket(LocalSocket socket) {
        this.socket = socket;
    }

    /** Uptime of the last input, 0 before any. */
    long lastInput() {
        return lastInput;
    }

    @Override
    public InputStream getInputStream() throws IOException {
        return new FilterInputStream(socket.getInputStream()) {
            @Override
            public int read() throws IOException {
                int value = super.read();
                lastInput = SystemClock.uptimeMillis();
                return value;
            }

            @Override
            public int read(byte[] buffer, int offset, int length) throws IOException {
                int count = super.read(buffer, offset, length);
                lastInput = SystemClock.uptimeMillis();
                return count;
            }
        };
    }

    @Override
    public OutputStream getOutputStream() throws IOException {
        return socket.getOutputStream();
    }
}
