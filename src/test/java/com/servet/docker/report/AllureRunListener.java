package com.servet.docker.report;

import io.qameta.allure.Allure;
import io.qameta.allure.model.Label;
import org.testng.IInvokedMethod;
import org.testng.IInvokedMethodListener;
import org.testng.ISuite;
import org.testng.ISuiteListener;
import org.testng.ITestResult;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;

public class AllureRunListener implements IInvokedMethodListener, ISuiteListener {

    private static final Path ENV_FILE = Paths.get("target", "allure-results", "environment.properties");

    @Override
    public void onStart(ISuite suite) {
        try {
            if (!Files.exists(ENV_FILE)) {
                Files.createDirectories(ENV_FILE.getParent());
                String browser = System.getenv("BROWSER");
                if (browser == null || browser.isBlank()) {
                    browser = "none";
                }
                String jdk = System.getProperty("java.specification.version");
                String baseImage = System.getenv("BASE_IMAGE");
                if (baseImage == null || baseImage.isBlank()) {
                    baseImage = "unknown";
                }
                String gridVersion = System.getenv("GRID_VERSION");
                if (gridVersion == null || gridVersion.isBlank()) {
                    gridVersion = "4.52.0";
                }
                String commit = System.getenv("GIT_COMMIT");
                if (commit == null || commit.isBlank()) {
                    commit = "unknown";
                }
                String content = "browser=" + browser + "\n" +
                                 "jdk=" + jdk + "\n" +
                                 "base.image=" + baseImage + "\n" +
                                 "grid.version=" + gridVersion + "\n" +
                                 "commit=" + commit;
                Files.writeString(ENV_FILE, content, StandardCharsets.UTF_8);
            }
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }

    @Override
    public void onFinish(ISuite suite) {
    }

    @Override
    public void beforeInvocation(IInvokedMethod method, ITestResult testResult) {
        if (method.isTestMethod()) {
            String browser = browserOf(testResult);
            Allure.parameter("browser", browser);
            Allure.parameter("jdk", System.getProperty("java.specification.version"));
        }
    }

    @Override
    public void afterInvocation(IInvokedMethod method, ITestResult testResult) {
        if (method.isTestMethod() && testResult.getStatus() == ITestResult.SUCCESS && RetryOnceAnalyzer.wasRetried(testResult)) {
            Allure.getLifecycle().updateTestCase(testCase -> testCase.getLabels().add(new Label().setName("flaky").setValue("true")));
        }
    }

    private String browserOf(ITestResult testResult) {
        if (testResult.getTestClass().getRealClass().getPackageName().contains(".api")) {
            return "none";
        }
        return com.servet.docker.config.Settings.browser();
    }
}
