package com.servet.docker.ui;

import com.servet.docker.config.Settings;
import org.openqa.selenium.WebDriver;
import org.openqa.selenium.chrome.ChromeDriver;
import org.openqa.selenium.chrome.ChromeOptions;
import org.openqa.selenium.remote.RemoteWebDriver;

import java.net.URI;
import java.net.URL;
import java.util.Optional;

public class DriverFactory {

    public static WebDriver createDriver() {
        ChromeOptions options = new ChromeOptions();

        if (Settings.headless()) {
            options.addArguments("--headless=new");
        }
        options.addArguments("--no-sandbox");
        options.addArguments("--disable-dev-shm-usage");
        options.addArguments("--window-size=1280,900");

        Optional<String> seleniumUrl = Settings.seleniumUrl();

        try {
            if (seleniumUrl.isPresent()) {
                URL url = URI.create(seleniumUrl.get()).toURL();
                return new RemoteWebDriver(url, options);
            } else {
                return new ChromeDriver(options);
            }
        } catch (Exception e) {
            throw new RuntimeException("Failed to create WebDriver", e);
        }
    }
}
