package com.servet.perf;

import io.gatling.javaapi.core.ChainBuilder;
import io.gatling.javaapi.core.FeederBuilder;

import static io.gatling.javaapi.core.CoreDsl.*;
import static io.gatling.javaapi.http.HttpDsl.*;

public final class BookingFlow {
    private BookingFlow() {}

    public static ChainBuilder scenarioChain() {
        FeederBuilder<String> feeder = csv("bookings.csv").circular();

        return exec(session -> session
                .set("user", PerfConfig.user())
                .set("password", PerfConfig.password()))
            .exec(
                http("auth")
                    .post(PerfConfig.baseUrl() + "/auth")
                    .header("Accept", "application/json")
                    .header("Content-Type", "application/json")
                    .body(StringBody("{\"username\":\"#{user}\",\"password\":\"#{password}\"}"))
                    .check(
                        status().is(200),
                        jsonPath("$.token").saveAs("token")
                    )
            )
            .exec(
                http("list bookings")
                    .get(PerfConfig.baseUrl() + "/booking")
                    .header("Accept", "application/json")
                    .check(
                        status().is(200),
                        jsonPath("$[*].bookingid").findRandom().saveAs("bookingId")
                    )
            )
            .exec(
                http("get booking")
                    .get(PerfConfig.baseUrl() + "/booking/#{bookingId}")
                    .header("Accept", "application/json")
                    .check(
                        status().is(200),
                        substring("firstname").exists()
                    )
            )
            .feed(feeder)
            .exec(
                http("create booking")
                    .post(PerfConfig.baseUrl() + "/booking")
                    .header("Accept", "application/json")
                    .header("Content-Type", "application/json")
                    .body(StringBody("{\"firstname\":\"#{firstname}\",\"lastname\":\"#{lastname}\",\"totalprice\":#{totalprice},\"depositpaid\":#{depositpaid},\"bookingdates\":{\"checkin\":\"#{checkin}\",\"checkout\":\"#{checkout}\"},\"additionalneeds\":\"#{additionalneeds}\"}"))
                    .check(
                        status().is(200),
                        jsonPath("$.bookingid").saveAs("newBookingId"),
                        jsonPath("$.booking.firstname").isEL("#{firstname}")
                    )
            )
            .exec(
                http("update booking")
                    .put(PerfConfig.baseUrl() + "/booking/#{newBookingId}")
                    .header("Accept", "application/json")
                    .header("Content-Type", "application/json")
                    .header("Cookie", "token=#{token}")
                    .body(StringBody("{\"firstname\":\"#{firstname}\",\"lastname\":\"#{lastname}\",\"totalprice\":#{totalprice},\"depositpaid\":#{depositpaid},\"bookingdates\":{\"checkin\":\"#{checkin}\",\"checkout\":\"#{checkout}\"},\"additionalneeds\":\"#{additionalneeds}\"}"))
                    .check(
                        status().is(200),
                        jsonPath("$.firstname").isEL("#{firstname}")
                    )
            );
    }
}
