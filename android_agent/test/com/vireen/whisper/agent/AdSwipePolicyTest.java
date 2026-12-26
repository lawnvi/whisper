package com.vireen.whisper.agent;

import java.util.Arrays;

/** Host test with the wording 红果免费漫剧 7.5.1 showed or carries in its resources. */
public final class AdSwipePolicyTest {
    public static void main(String[] args) {
        for (String text : new String[] {"上滑继续观看短剧", "上滑继续看短剧", "继续上滑观看短剧", "上滑精彩继续", "广告也有戏，上滑继续追剧"}) {
            check(finished(text), text);
        }
        // Still counting, or something else is asked for: hands off.
        for (String text : new String[] {"4s后可继续上滑观看短剧", "3秒后可继续上滑观看短剧", "5s后上滑精彩继续", "进入直播间观看10s，可立即上滑", "上滑看下一集"}) {
            check(!finished(text), text);
        }
        // The user's own words: the same rule, whatever number is in them.
        check(AdSwipePolicy.finished("向上轻扫看下一集", "轻扫看下一集"), "own words");
        check(AdSwipePolicy.finished("跳过 0s", "跳过 0s"), "a number in the word itself");
        check(!AdSwipePolicy.finished("3s 轻扫看下一集", "轻扫看下一集"), "own words, still counting");
        check(AdSwipePolicy.clean(Arrays.asList(" ", "")).equals(AdSwipePolicy.DEFAULT_WORDS), "none: the usual ones");
        check(AdSwipePolicy.clean(Arrays.asList(" 继续看 ", "")).equals(Arrays.asList("继续看")), "trimmed");

        AdSwipePolicy policy = new AdSwipePolicy();
        long quiet = AdSwipePolicy.QUIET_MS;
        check(!policy.look(true, 1216, 2656, quiet), "the first look only learns the size");
        check(!policy.look(true, 1192, 2656, quiet), "the window is still resizing");
        check(!policy.look(true, 1192, 2656, quiet - 1), "the user is doing something");
        for (int i = 0; i < AdSwipePolicy.MAX_TRIES; i++) {
            check(policy.look(true, 1192, 2656, quiet), "try " + i);
        }
        check(!policy.look(true, 1192, 2656, quiet), "gives up on an ad that stays");
        check(!policy.look(false, 1192, 2656, quiet), "an episode is left alone");
        check(policy.look(true, 1192, 2656, quiet), "the next ad starts over");
        System.out.println("AdSwipePolicyTest: passed");
    }

    private static boolean finished(String text) {
        for (String word : AdSwipePolicy.DEFAULT_WORDS) {
            if (AdSwipePolicy.finished(text, word)) {
                return true;
            }
        }
        return false;
    }

    private static void check(boolean ok, String what) {
        if (!ok) {
            throw new AssertionError(what);
        }
    }
}
