package com.servet.perf;

import static io.gatling.javaapi.core.CoreDsl.*;
import static io.gatling.javaapi.http.HttpDsl.*;
import io.gatling.javaapi.core.Simulation;
import io.gatling.javaapi.core.ScenarioBuilder;
import io.gatling.javaapi.core.OpenInjectionStep;
import io.gatling.javaapi.core.Assertion;
import io.gatling.javaapi.http.HttpProtocolBuilder;

public class SmokeSimulation extends Simulation {

    HttpProtocolBuilder protocol = http.baseUrl(PerfConfig.baseUrl()).acceptHeader("application/json").contentTypeHeader("application/json");

    ScenarioBuilder scn = scenario("booking-flow").exec(BookingFlow.scenarioChain());

    {
        setUp(
            scn.injectOpen(atOnceUsers(1))
        ).protocols(protocol)
        .assertions(
            global().failedRequests().percent().lt(PerfConfig.errorRatePct()),
            global().responseTime().percentile(95.0).lt(PerfConfig.p95Ms()),
            global().responseTime().percentile(99.0).lt(PerfConfig.p99Ms()),
            global().successfulRequests().percent().gte(PerfConfig.smokeSuccessPct())
        );
    }
}
