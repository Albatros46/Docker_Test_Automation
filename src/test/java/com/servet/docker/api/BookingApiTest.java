package com.servet.docker.api;

import io.qameta.allure.restassured.AllureRestAssured;
import com.servet.docker.config.Settings;
import io.restassured.RestAssured;
import io.restassured.config.HttpClientConfig;
import io.restassured.config.RestAssuredConfig;
import io.restassured.response.Response;
import org.testng.annotations.BeforeClass;
import org.testng.annotations.Test;

import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;

@Test(groups = "api")
public class BookingApiTest {

    @BeforeClass
    public void setup() {
        RestAssured.filters(new AllureRestAssured());
        RestAssured.baseURI = Settings.apiBaseUrl();
        // a hung public host must fail the test, not stall the suite
        RestAssured.config = RestAssuredConfig.config().httpClient(HttpClientConfig.httpClientConfig()
                .setParam("http.connection.timeout", 10_000)
                .setParam("http.socket.timeout", 15_000));
    }

    @Test
    public void testPingEndpoint() {
        Response response = RestAssured.given()
                .when()
                .get("/ping");

        assertThat(response.getStatusCode()).isEqualTo(201);
    }

    @Test
    public void testCreateAndRetrieveBooking() {
        Map<String, Object> bookingDates = Map.of(
                "checkin", "2027-01-10",
                "checkout", "2027-01-12"
        );

        Map<String, Object> booking = Map.of(
                "firstname", "Servet",
                "lastname", "Docker",
                "totalprice", 123,
                "depositpaid", true,
                "bookingdates", bookingDates,
                "additionalneeds", "Breakfast"
        );

        Response createResponse = RestAssured.given()
                .contentType("application/json")
                .body(booking)
                .when()
                .post("/booking");

        assertThat(createResponse.getStatusCode()).isEqualTo(200);

        int bookingId = createResponse.jsonPath().getInt("bookingid");
        assertThat(bookingId).isPositive();

        Response getResponse = RestAssured.given()
                .when()
                .get("/booking/" + bookingId);

        assertThat(getResponse.jsonPath().getString("firstname")).isEqualTo("Servet");
        assertThat(getResponse.jsonPath().getInt("totalprice")).isEqualTo(123);
    }
}
