package com.servet.docker.ui;

import com.servet.docker.config.Settings;
import io.qameta.allure.Step;
import org.openqa.selenium.By;
import org.openqa.selenium.WebDriver;
import org.openqa.selenium.support.ui.ExpectedConditions;
import org.openqa.selenium.support.ui.WebDriverWait;
import org.testng.annotations.AfterMethod;
import org.testng.annotations.BeforeMethod;
import org.testng.annotations.Test;

import java.time.Duration;

import static org.assertj.core.api.Assertions.assertThat;

@Test(groups = "ui")
public class SauceDemoLoginTest {

    private static final ThreadLocal<WebDriver> DRIVER = new ThreadLocal<>();
    private static final ThreadLocal<WebDriverWait> WAIT = new ThreadLocal<>();

    public WebDriver driver() {
        return DRIVER.get();
    }

    @Step("Open the login page")
    void openLoginPage() {
        DRIVER.get().get(Settings.uiBaseUrl());
    }

    @Step("Enter the user name {userName}")
    void enterUserName(String userName) {
        WAIT.get().until(ExpectedConditions.visibilityOfElementLocated(By.cssSelector("#user-name"))).sendKeys(userName);
    }

    @Step("Enter the password and submit the form")
    void submitPassword(String password) {
        DRIVER.get().findElement(By.cssSelector("#password")).sendKeys(password);
        DRIVER.get().findElement(By.cssSelector("#login-button")).click();
    }

    @BeforeMethod
    public void setup() {
        WebDriver d = DriverFactory.createDriver();
        DRIVER.set(d);
        WAIT.set(new WebDriverWait(d, Duration.ofSeconds(10)));
    }

    @AfterMethod(alwaysRun = true)
    public void teardown() {
        WebDriver d = DRIVER.get();
        if (d != null) {
            try {
                d.quit();
            } finally {
                DRIVER.remove();
                WAIT.remove();
            }
        }
    }

    @Test
    public void testSuccessfulLogin() {
        openLoginPage();
        enterUserName("standard_user");
        submitPassword("secret_sauce");

        WAIT.get().until(ExpectedConditions.presenceOfElementLocated(By.cssSelector(".title")));

        String title = DRIVER.get().findElement(By.cssSelector(".title")).getText();
        assertThat(title).isEqualTo("Products");
    }

    @Test
    public void testLockedOutUser() {
        openLoginPage();
        enterUserName("locked_out_user");
        submitPassword("secret_sauce");

        WAIT.get().until(ExpectedConditions.presenceOfElementLocated(By.cssSelector("[data-test='error']")));

        String errorText = DRIVER.get().findElement(By.cssSelector("[data-test='error']")).getText();
        assertThat(errorText).containsIgnoringCase("locked out");
    }
}
