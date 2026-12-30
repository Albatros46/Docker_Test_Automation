package com.servet.docker.report;

import org.testng.IRetryAnalyzer;
import org.testng.ITestResult;

import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicBoolean;

public class RetryOnceAnalyzer implements IRetryAnalyzer {
    private static final boolean ENABLED = "1".equals(System.getenv("RETRY_FAILED"));
    private static final Set<String> RETRIED = ConcurrentHashMap.newKeySet();
    private final AtomicBoolean retried = new AtomicBoolean(false);

    public boolean retry(ITestResult result) {
        if (!ENABLED) {
            return false;
        }
        if (!retried.compareAndSet(false, true)) {
            return false;
        }
        RETRIED.add(keyOf(result));
        return true;
    }

    public static boolean wasRetried(ITestResult result) {
        return RETRIED.contains(keyOf(result));
    }

    private static String keyOf(ITestResult result) {
        return result.getTestClass().getName() + "#" + result.getMethod().getMethodName();
    }
}
