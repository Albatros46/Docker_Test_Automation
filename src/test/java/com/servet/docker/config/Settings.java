package com.servet.docker.config;

import java.util.Locale;
import java.util.Optional;

public final class Settings {
    private Settings() {}

    public static String apiBaseUrl() {
        return getProperty("API_BASE_URL", "https://restful-booker.herokuapp.com");
    }

    public static String uiBaseUrl() {
        return getProperty("UI_BASE_URL", "https://www.saucedemo.com");
    }

    public static Optional<String> seleniumUrl() {
        String url = getProperty("SELENIUM_URL", "");
        return url.isBlank() ? Optional.empty() : Optional.of(url);
    }

    public static boolean headless() {
        return Boolean.parseBoolean(getProperty("HEADLESS", "true"));
    }

    public static String browser() {
        String value = getProperty("BROWSER", "chrome");
        value = value.trim().toLowerCase(Locale.ROOT);
        if ("chrome".equals(value) || "firefox".equals(value)) {
            return value;
        } else {
            throw new IllegalArgumentException("Unsupported BROWSER: " + value + ", use chrome or firefox");
        }
    }

    private static String getProperty(String key, String defaultValue) {
        String envValue = System.getenv(key);
        if (envValue != null && !envValue.isBlank()) {
            return envValue;
        }
        return System.getProperty(key, defaultValue);
    }
}
