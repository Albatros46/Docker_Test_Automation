package com.servet.docker.ui;

import com.servet.docker.config.Settings;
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

    private WebDriver driver;
    private WebDriverWait wait;

    @BeforeMethod
    public void setup() {
        driver = DriverFactory.createDriver();
        wait = new WebDriverWait(driver, Duration.ofSeconds(10));
    }

    @AfterMethod(alwaysRun = true)
    public void teardown() {
        if (driver != null) {
            driver.quit();
        }
    }

    @Test
    public void testSuccessfulLogin() {
        driver.get(Settings.uiBaseUrl());

        wait.until(ExpectedConditions.visibilityOfElementLocated(By.cssSelector("#user-name"))).sendKeys("standard_user");
        driver.findElement(By.cssSelector("#password")).sendKeys("secret_sauce");
        driver.findElement(By.cssSelector("#login-button")).click();

        wait.until(ExpectedConditions.presenceOfElementLocated(By.cssSelector(".title")));

        String title = driver.findElement(By.cssSelector(".title")).getText();
        assertThat(title).isEqualTo("Products");
    }

    @Test
    public void testLockedOutUser() {
        driver.get(Settings.uiBaseUrl());

        wait.until(ExpectedConditions.visibilityOfElementLocated(By.cssSelector("#user-name"))).sendKeys("locked_out_user");
        driver.findElement(By.cssSelector("#password")).sendKeys("secret_sauce");
        driver.findElement(By.cssSelector("#login-button")).click();

        wait.until(ExpectedConditions.presenceOfElementLocated(By.cssSelector("[data-test='error']")));

        String errorText = driver.findElement(By.cssSelector("[data-test='error']")).getText();
        assertThat(errorText).containsIgnoringCase("locked out");
    }
}
