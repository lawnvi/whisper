package com.vireen.whisper.agent;

import com.genymobile.scrcpy.device.Device;
import com.genymobile.scrcpy.util.Ln;

import android.os.SystemClock;
import android.view.InputDevice;
import android.view.MotionEvent;

import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.TimeUnit;

/**
 * Swipes a streamed short-drama app on to the next episode once an ad has
 * run its time. Off until the viewer asks; looks at the stream's own display
 * every few seconds and never at the phone's screen.
 */
final class AdSwipe {

    /** Apps whose ad wording {@link AdSwipePolicy} knows. */
    private static final Set<String> APPS = new HashSet<>(Arrays.asList("com.kylin.read", "com.phoenix.read"));

    /** Below {@link UiTree}'s idle time, so it stays connected in between. */
    private static final int MAX_SECONDS = 20;
    private static final int MIN_SECONDS = 2;
    private static final long SWIPE_MS = 300;
    private static final long STEP_MS = 10;

    private final AgentStream stream;
    private final UiTree ui;
    private final String appId;
    private ScheduledExecutorService timer;
    private int seconds;
    private List<String> words = AdSwipePolicy.DEFAULT_WORDS;
    private boolean stopped;
    private String lastError = "";

    AdSwipe(AgentStream stream, UiTree ui, String appId) {
        this.stream = stream;
        this.ui = ui;
        this.appId = appId;
    }

    /** Looks every [value] seconds for one of [wanted] from now on; 0 turns it off. */
    synchronized void set(int value, List<String> wanted) {
        final List<String> nextWords = AdSwipePolicy.clean(wanted);
        int next = value <= 0 ? 0 : Math.max(MIN_SECONDS, Math.min(MAX_SECONDS, value));
        if (stopped || (next == seconds && nextWords.equals(words)) || !APPS.contains(appId)) {
            return;
        }
        end();
        seconds = next;
        words = nextWords;
        if (next == 0) {
            return;
        }
        final AdSwipePolicy policy = new AdSwipePolicy();
        timer = Executors.newSingleThreadScheduledExecutor(task -> {
            Thread thread = new Thread(task, "agent-ad-swipe");
            thread.setDaemon(true);
            return thread;
        });
        timer.scheduleWithFixedDelay(() -> check(policy, nextWords), next, next, TimeUnit.SECONDS);
    }

    synchronized void stop() {
        stopped = true;
        end();
    }

    /** Lets a check under way finish, then drops the accessibility connection. */
    private void end() {
        if (timer != null) {
            timer.execute(ui::release);
            timer.shutdown();
            timer = null;
        }
    }

    private void check(AdSwipePolicy policy, List<String> wanted) {
        try {
            int display = stream.displayId();
            // Display 0 is the phone's own screen. A window the viewer has
            // covered only stops its picture: the app plays on, ads too.
            if (display <= 0) {
                return;
            }
            UiTree.AdScreen screen = ui.adScreen(display, appId, wanted);
            if (screen == null) {
                return;
            }
            if (policy.look(screen.finishedAd, screen.width, screen.height, stream.sinceInputMs())) {
                boolean sent = swipeUp(display, screen.width / 2f, screen.height * 0.75f, screen.height * 0.25f);
                Ln.i("stream " + stream.id() + " ad over, swiped: " + sent);
            }
            lastError = "";
        } catch (Throwable t) {
            // The display is going away, or another tool holds UiAutomation.
            String error = String.valueOf(t.getMessage());
            if (!error.equals(lastError)) {
                lastError = error;
                Ln.w("ad check failed: " + error);
            }
        }
    }

    private static boolean swipeUp(int display, float x, float from, float to) {
        long down = SystemClock.uptimeMillis();
        if (!inject(display, down, MotionEvent.ACTION_DOWN, x, from)) {
            return false;
        }
        boolean moved = true;
        long elapsed;
        while (moved && (elapsed = SystemClock.uptimeMillis() - down) < SWIPE_MS) {
            moved = inject(display, down, MotionEvent.ACTION_MOVE, x, from + (to - from) * elapsed / SWIPE_MS);
            SystemClock.sleep(STEP_MS);
        }
        // The finger never stays down, whatever happened on the way.
        return inject(display, down, moved ? MotionEvent.ACTION_UP : MotionEvent.ACTION_CANCEL, x, to) && moved;
    }

    private static boolean inject(int display, long down, int action, float x, float y) {
        float pressure = action == MotionEvent.ACTION_UP ? 0f : 1f;
        MotionEvent event = MotionEvent.obtain(down, SystemClock.uptimeMillis(), action, x, y, pressure, 1f, 0, 1f, 1f, 0, 0);
        event.setSource(InputDevice.SOURCE_TOUCHSCREEN);
        try {
            return Device.injectEvent(event, display, Device.INJECT_MODE_ASYNC);
        } finally {
            event.recycle();
        }
    }
}
