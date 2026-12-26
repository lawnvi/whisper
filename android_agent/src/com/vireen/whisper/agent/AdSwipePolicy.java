package com.vireen.whisper.agent;

import java.util.regex.Pattern;

/**
 * Decides when {@link AdSwipe} swipes; pure, testable on the host. The app
 * holds an ad for a few seconds ("4s后可继续上滑观看短剧") and then says it can
 * be swiped away ("上滑继续观看短剧"): only the second is acted on.
 */
final class AdSwipePolicy {

    /** Both must be on the screen: the ad's mark and the finished prompt. */
    static final String AD_MARK = "广告";
    static final String PROMPT_WORD = "上滑";

    static final int MAX_TRIES = 3;
    static final long QUIET_MS = 1500;

    private static final Pattern PROMPT = Pattern.compile("上滑继续|继续上滑|上滑精彩继续");
    private static final Pattern COUNTDOWN = Pattern.compile("\\d+\\s*(s|S|秒)|后可");

    private int width;
    private int height;
    private int tries;

    /** Whether [text] is the prompt of an ad whose countdown is over. */
    static boolean finished(String text) {
        return PROMPT.matcher(text).find() && !COUNTDOWN.matcher(text).find();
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
