package com.servet.docker.report;

import org.testng.IInvokedMethod;
import org.testng.IInvokedMethodListener;
import org.testng.ITestResult;
import com.servet.docker.ui.SauceDemoLoginTest;
import org.openqa.selenium.OutputType;
import org.openqa.selenium.TakesScreenshot;
import org.openqa.selenium.WebDriver;
import io.qameta.allure.Allure;
import java.io.ByteArrayInputStream;

public class AllureUiListener implements IInvokedMethodListener {

    public AllureUiListener() {
    }

    public void beforeInvocation(IInvokedMethod method, ITestResult testResult) {
    }

    public void afterInvocation(IInvokedMethod method, ITestResult testResult) {
        if (method.isTestMethod() && testResult.getStatus() == ITestResult.FAILURE && testResult.getInstance() instanceof SauceDemoLoginTest) {
            SauceDemoLoginTest testInstance = (SauceDemoLoginTest) testResult.getInstance();
            WebDriver driver = testInstance.driver();
            if (driver != null) {
                try {
                    byte[] png = ((TakesScreenshot) driver).getScreenshotAs(OutputType.BYTES);
                    Allure.addAttachment("Screenshot", "image/png", new ByteArrayInputStream(png), "png");
                    Allure.addAttachment("Page source", "text/html", driver.getPageSource(), "html");
                } catch (RuntimeException e) {
                    System.err.println("AllureUiListener: attachment failed: " + e.getMessage());
                }
            }
        }
    }
}
