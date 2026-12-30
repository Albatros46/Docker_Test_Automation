package com.servet.docker.report;

import org.testng.IAnnotationTransformer;
import org.testng.annotations.ITestAnnotation;

public class RetryRegistrationListener implements IAnnotationTransformer {

    public RetryRegistrationListener() {
    }

    @Override
    public void transform(ITestAnnotation annotation, Class testClass, java.lang.reflect.Constructor testConstructor, java.lang.reflect.Method testMethod) {
        if (!"1".equals(System.getenv("RETRY_FAILED"))) {
            return;
        }

        if (testClass != null && testClass.getPackageName().contains(".api")) {
            return;
        }

        annotation.setRetryAnalyzer(RetryOnceAnalyzer.class);
    }
}
