package com.servet.perf;

import static io.gatling.javaapi.core.CoreDsl.*;
import static io.gatling.javaapi.http.HttpDsl.*;
import io.gatling.javaapi.core.Simulation;
import io.gatling.javaapi.core.ScenarioBuilder;
import io.gatling.javaapi.http.HttpProtocolBuilder;
import com.servet.perf.PerfConfig;
import com.servet.perf.BookingFlow;
import java.time.Duration;

public class SpikeSimulation extends Simulation {

    HttpProtocolBuilder protocol = http.baseUrl(PerfConfig.baseUrl()).acceptHeader("application/json").contentTypeHeader("application/json");

    ScenarioBuilder scn = scenario("booking-flow").exec(BookingFlow.scenarioChain());

    {
        setUp(scn.injectClosed(
            constantConcurrentUsers(PerfConfig.spikeBaseUsers()).during(Duration.ofSeconds(30)),
            constantConcurrentUsers(PerfConfig.spikePeakUsers()).during(Duration.ofSeconds(60)),
            constantConcurrentUsers(PerfConfig.spikeBaseUsers()).during(Duration.ofSeconds(30))
        )).protocols(protocol).assertions(
            global().failedRequests().percent().lt(PerfConfig.errorRatePct()),
            global().responseTime().percentile(95.0).lt(PerfConfig.p95Ms()),
            global().responseTime().percentile(99.0).lt(PerfConfig.p99Ms())
        );
    }
}
