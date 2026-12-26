package com.vireen.whisper.agent;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.List;
import java.util.regex.Pattern;

/**
 * Decides when {@link AdSwipe} swipes; pure, testable on the host. The app
 * holds an ad for a few seconds ("4s后可继续上滑观看短剧") and then says it can
 * be swiped away ("上滑继续观看短剧"): only the second is acted on.
 */
final class AdSwipePolicy {

    /** On the screen with every ad; without it nothing is swiped. */
    static final String AD_MARK = "广告";

    /** For viewers that send no words of their own. */
    static final List<String> DEFAULT_WORDS = Collections.unmodifiableList(Arrays.asList("上滑继续", "继续上滑", "上滑精彩继续"));
    static final int MAX_WORDS = 8;

    static final int MAX_TRIES = 3;
    static final long QUIET_MS = 1500;

    private static final Pattern COUNTDOWN = Pattern.compile("\\d+\\s*(s|S|秒)|后可");

    private int width;
    private int height;
    private int tries;

    /** The words to look for: [wanted] without empty ones, or the usual ones. */
    static List<String> clean(List<String> wanted) {
        List<String> kept = new ArrayList<>();
        for (String word : wanted) {
            if (!word.trim().isEmpty() && kept.size() < MAX_WORDS) {
                kept.add(word.trim());
            }
        }
        return kept.isEmpty() ? DEFAULT_WORDS : kept;
    }

    /**
     * Whether [text] says [word] and has no countdown around it. The word
     * itself may have a number in it.
     */
    static boolean finished(String text, String word) {
        return text.contains(word) && !COUNTDOWN.matcher(text.replace(word, " ")).find();
    }

    /**
     * One look at the screen: whether to swipe now. Not while the window is
     * still changing size (the app lays out again and drops the swipe), not
     * right after the user's own input, and only a few times for one ad.
     */
    boolean look(boolean finishedAd, int width, int height, long sinceInputMs) {
        boolean settled = width == this.width && height == this.height;
        this.width = width;
        this.height = height;
        if (!finishedAd) {
            tries = 0;
            return false;
        }
        if (!settled || sinceInputMs < QUIET_MS || tries >= MAX_TRIES) {
            return false;
        }
        tries++;
        return true;
    }
}
