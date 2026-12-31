package com.servet.perf;

import java.net.URI;
import java.net.URISyntaxException;
import java.util.Locale;
import java.util.Set;

public final class PerfConfig {

    private static final String DEFAULT_BASE_URL = "http://booker:3001";
    private static final String ENV_BASE_URL = "PERF_BASE_URL";
    private static final String ENV_ALLOW_REMOTE = "PERF_ALLOW_REMOTE";
    private static final String ALLOW_REMOTE_VALUE = "1";

    private static final Set<String> ALLOWED_HOSTS = Set.of(
            "localhost",
            "127.0.0.1",
            "booker",
            "booker-debug"
    );

    private static String cachedBaseUrl;

    private PerfConfig() {
    }

    public static synchronized String baseUrl() {
        if (cachedBaseUrl == null) {
            cachedBaseUrl = resolveBaseUrl();
        }
        return cachedBaseUrl;
    }

    private static String resolveBaseUrl() {
        String baseUrl = System.getenv(ENV_BASE_URL);
        if (baseUrl == null) {
            baseUrl = DEFAULT_BASE_URL;
        }

        try {
            URI uri = new URI(baseUrl);

            if (!ALLOW_REMOTE_VALUE.equals(System.getenv(ENV_ALLOW_REMOTE))) {
                String host = uri.getHost();
                String normalizedHost = host == null
                        ? null
                        : host.toLowerCase(Locale.ROOT);

                if (normalizedHost == null || !ALLOWED_HOSTS.contains(normalizedHost)) {
                    throw new IllegalStateException(
                            "Refused base URL " + baseUrl
                                    + ": performance tests run only against the local restful-booker "
                                    + "(localhost, 127.0.0.1, booker, booker-debug)"
                    );
                }
            }
        } catch (URISyntaxException e) {
            throw new IllegalStateException("Invalid base URL: " + baseUrl, e);
        }

        return baseUrl;
    }

    public static String user() {
        String value = System.getenv("PERF_USER");
        return value != null ? value : "admin";
    }

    public static String password() {
        String value = System.getenv("PERF_PASSWORD");
        return value != null ? value : "password123";
    }

    public static int intProp(String name, int defaultValue) {
        String value = System.getProperty(name);
        if (value == null || value.isBlank()) {
            return defaultValue;
        }
        return Integer.parseInt(value.trim());
    }

    public static double errorRatePct() {
        return Double.parseDouble(System.getProperty("perf.errorRatePct", "1.0"));
    }

    public static int p95Ms() {
        String fromEnv = System.getenv("PERF_P95_MS");
        String value = System.getProperty("perf.p95Ms",
                fromEnv == null || fromEnv.isBlank() ? "500" : fromEnv.trim());
        return Integer.parseInt(value);
    }

    public static int p99Ms() {
        return Integer.parseInt(System.getProperty("perf.p99Ms", "1000"));
    }

    public static double smokeSuccessPct() {
        return Double.parseDouble(System.getProperty("perf.smokeSuccessPct", "100.0"));
    }

    public static int loadUsers() {
        return intProp("perf.loadUsers", 20);
    }

    public static int loadRampSeconds() {
        return intProp("perf.loadRampSeconds", 60);
    }

    public static int loadHoldSeconds() {
        return intProp("perf.loadHoldSeconds", 120);
    }

    public static int spikeBaseUsers() {
        return intProp("perf.spikeBaseUsers", 5);
    }

    public static int spikePeakUsers() {
        return intProp("perf.spikePeakUsers", 50);
    }
}
