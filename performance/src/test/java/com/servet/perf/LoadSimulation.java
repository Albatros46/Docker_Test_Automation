package com.servet.perf;

import static io.gatling.javaapi.core.CoreDsl.*;
import static io.gatling.javaapi.http.HttpDsl.*;
import io.gatling.javaapi.core.Simulation;
import io.gatling.javaapi.core.ScenarioBuilder;
import io.gatling.javaapi.core.OpenInjectionStep;
import io.gatling.javaapi.http.HttpProtocolBuilder;
import java.time.Duration;

public class LoadSimulation extends Simulation {

    private final ScenarioBuilder scn = scenario("booking-flow").exec(BookingFlow.scenarioChain());

    private final HttpProtocolBuilder protocol = http
        .baseUrl(PerfConfig.baseUrl())
        .acceptHeader("application/json")
        .contentTypeHeader("application/json");

    {
        setUp(
            scn.injectClosed(
                rampConcurrentUsers(0).to(PerfConfig.loadUsers()).during(Duration.ofSeconds(PerfConfig.loadRampSeconds())),
                constantConcurrentUsers(PerfConfig.loadUsers()).during(Duration.ofSeconds(PerfConfig.loadHoldSeconds()))
            )
        ).protocols(protocol)
        .assertions(
            global().failedRequests().percent().lt(PerfConfig.errorRatePct()),
            global().responseTime().percentile(95.0).lt(PerfConfig.p95Ms()),
            global().responseTime().percentile(99.0).lt(PerfConfig.p99Ms())
        );
    }
}
