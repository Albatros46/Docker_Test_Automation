package com.servet.docker.flaky;

import org.testng.annotations.Test;
import java.util.concurrent.atomic.AtomicInteger;

public class FlakyDemoTest {
    private static final AtomicInteger ATTEMPTS = new AtomicInteger();

    @Test(groups = "flaky-demo")
    public void testFailsOnFirstAttemptOnly() {
        if (ATTEMPTS.incrementAndGet() == 1) {
            throw new AssertionError("Deliberate failure on the first attempt (flaky demo)");
        }
    }
}
