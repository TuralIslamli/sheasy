package app.sheasy.appointments;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.config.TimeConfig;
import com.fasterxml.jackson.databind.JsonNode;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

/** QA (Idrak): APPT-01 boundaries through the API and the database constraints, and the product decisions D-73. */
class AppointmentsQaBoundaryTest extends AppointmentsTestBase {

    private static String custom(Instant startsAt, int minutes, String price) {
        return "{\"client\":{\"name\":\"Aysel\"},\"serviceName\":\"X\",\"durationMinutes\":" + minutes + ",\"priceAmount\":\"" + price
                + "\",\"startsAt\":\"" + startsAt + "\"}";
    }

    private Instant lastActivity(UUID client) {
        return jdbc.queryForObject("SELECT last_activity_at FROM clients WHERE id = ?", OffsetDateTime.class, client).toInstant();
    }

    private Instant updatedAt(Object id) {
        return jdbc.queryForObject("SELECT updated_at FROM appointments WHERE id = ?::uuid", OffsetDateTime.class, id.toString()).toInstant();
    }

    @Test
    void theLargestValuesPassTheApiAndTheDatabase() throws Exception {
        JsonNode longest = appointment(create(custom(slot(Duration.ofDays(3)), 720, "10000")), 201);
        JsonNode shortest = appointment(create(custom(slot(Duration.ofDays(5)), 5, "0")), 201);

        assertThat(longest.path("durationMinutes").asInt()).isEqualTo(720);
        assertThat(longest.path("priceAmount").asText()).isEqualTo("10000.00");
        assertThat(shortest.path("durationMinutes").asInt()).isEqualTo(5);
        assertThat(shortest.path("priceAmount").asText()).isEqualTo("0.00");
        assertInvalid(create(custom(slot(Duration.ofDays(7)), 725, "1")), "durationMinutes");
        assertInvalid(create(custom(slot(Duration.ofDays(7)), 7, "1")), "durationMinutes");
        assertInvalid(create(custom(slot(Duration.ofDays(7)), 30, "10000.01")), "priceAmount");
    }

    @Test
    void startsAtExactlyAYearAheadIsAcceptedThroughTheApi() throws Exception {
        Instant now = slot(Duration.ofMinutes(5)); // the next 5-minute boundary: the clock only moves forward
        clock.startAt(now); // and keeps running, so the request's now + 365 d is a few ms after the slot

        appointment(create(body(now.plus(Duration.ofDays(365)))), 201);
        assertInvalid(create(body(now.plus(Duration.ofDays(365)).plus(Duration.ofMinutes(5)))), "startsAt");
    }

    @Test
    void anAppointmentAtFiveToMidnightInBakuIsOnItsLocalDay() throws Exception {
        LocalDate day = LocalDate.now(TimeConfig.BUSINESS_ZONE).plusDays(5);
        Instant at = day.atTime(23, 55).atZone(TimeConfig.BUSINESS_ZONE).toInstant();

        String id = appointment(create(custom(at, 5, "0")), 201).path("id").asText();

        assertThat(ids(list(day.toString(), day.toString()))).containsExactly(id);
        assertThat(ids(list(day.plusDays(1).toString(), day.plusDays(1).toString()))).isEmpty();
    }

    @Test
    void anEditMayTouchItsNeighboursOnBothSides() throws Exception {
        Instant at = slot(Duration.ofDays(3));
        appointment(create(custom(at, 60, "0")), 201);
        appointment(create(custom(at.plus(Duration.ofMinutes(120)), 60, "0")), 201);
        String middle = appointment(create(custom(at.plus(Duration.ofMinutes(300)), 30, "0")), 201).path("id").asText();

        // [at+60, at+120) ends where the third starts and starts where the first ends.
        JsonNode moved = appointment(edit(middle, "{\"startsAt\":\"" + at.plus(Duration.ofMinutes(60)) + "\",\"durationMinutes\":60}"), 200);
        assertThat(Instant.parse(moved.path("endsAt").asText())).isEqualTo(at.plus(Duration.ofMinutes(120)));
        error(edit(middle, "{\"durationMinutes\":65}"), 409, "APPOINTMENT_OVERLAP");
    }

    @Test
    void theSameServiceIdDoesNotReapplyTheServiceAndAnInactiveServiceCanBeChosen() throws Exception {
        UUID service = service(business, "Pedikür", 45, "45.00");
        String id = appointment(create("{\"client\":{\"name\":\"Aysel\"},\"serviceId\":\"" + service + "\",\"priceAmount\":\"10\",\"startsAt\":\""
                + slot(Duration.ofDays(3)) + "\"}"), 201).path("id").asText();
        jdbc.update("UPDATE services SET name = 'Pedikür VIP', duration_minutes = 90, price_amount = 99 WHERE id = ?", service);

        JsonNode same = appointment(edit(id, "{\"serviceId\":\"" + service + "\"}"), 200);
        assertThat(same.path("serviceName").asText()).isEqualTo("Pedikür");
        assertThat(same.path("durationMinutes").asInt()).isEqualTo(45);
        assertThat(same.path("priceAmount").asText()).isEqualTo("10.00");

        UUID inactive = service(business, "Köhnə", 30, "15.00", false, false);
        JsonNode changed = appointment(edit(id, "{\"serviceId\":\"" + inactive + "\"}"), 200);
        assertThat(changed.path("serviceName").asText()).isEqualTo("Köhnə");
        assertThat(changed.path("durationMinutes").asInt()).isEqualTo(30);
        assertThat(changed.path("priceAmount").asText()).isEqualTo("15.00");
    }

    @Test
    void anotherClientIdDoesNotTouchTheActivityOfEitherClient() throws Exception {
        UUID first = client(business, "Leyla", null);
        UUID second = client(business, "Aysel", null);
        String id = appointment(create("{\"clientId\":\"" + first + "\",\"serviceName\":\"X\",\"durationMinutes\":30,\"startsAt\":\""
                + slot(Duration.ofDays(3)) + "\"}"), 201).path("id").asText();
        jdbc.update("UPDATE clients SET last_activity_at = now() - interval '30 days' WHERE id IN (?, ?)", first, second);
        Instant firstBefore = lastActivity(first);
        Instant secondBefore = lastActivity(second);

        appointment(edit(id, "{\"clientId\":\"" + second + "\"}"), 200);

        assertThat(lastActivity(first)).isEqualTo(firstBefore);
        assertThat(lastActivity(second)).isEqualTo(secondBefore);
    }

    @Test
    void aPatchWithoutRealChangesIsOkMovesUpdatedAtAndSkipsTheOverlapCheck() throws Exception {
        Instant at = slot(Duration.ofDays(3));
        appointment(create(body(at)), 201);
        JsonNode overlapping = appointment(create(with(body(at.plus(Duration.ofMinutes(30))), "\"allowOverlap\":true")), 201);
        String id = overlapping.path("id").asText();
        Instant before = updatedAt(id);
        clock.advance(Duration.ofMinutes(1));

        JsonNode same = appointment(edit(id, "{\"startsAt\":\"" + at.plus(Duration.ofMinutes(30)) + "\",\"durationMinutes\":60}"), 200);

        assertThat(updatedAt(id)).isAfter(before);
        assertThat(Instant.parse(same.path("updatedAt").asText())).isAfter(before);
        assertThat(same.path("startsAt")).isEqualTo(overlapping.path("startsAt"));
        assertThat(same.path("notes")).isEqualTo(overlapping.path("notes"));
    }

    @Test
    void completedOrNoShowBackToScheduledIsNotCheckedForOverlap() throws Exception {
        UUID owner = client(business, "Leyla", null);
        Instant at = slot(Duration.ofDays(-3));
        UUID completed = row(business, owner, "scheduled", at, 60);
        UUID noShow = row(business, owner, "scheduled", at.plus(Duration.ofMinutes(30)), 60);
        row(business, owner, "scheduled", at.plus(Duration.ofMinutes(15)), 60); // overlaps both

        appointment(status(completed, "completed"), 200);
        appointment(status(noShow, "no_show"), 200);

        assertThat(appointment(status(completed, "scheduled"), 200).path("status").asText()).isEqualTo("scheduled");
        assertThat(appointment(status(noShow, "scheduled"), 200).path("status").asText()).isEqualTo("scheduled");
    }

    /** FB-13b, release-1 §6.11 rule 6: a visit that is no longer completed does not keep the client up in the list. */
    @ParameterizedTest
    @ValueSource(strings = {"scheduled", "no_show"})
    void completingRaisesTheActivityAndLeavingCompletedLowersItBack(String to) throws Exception {
        UUID owner = client(business, "Leyla", null);
        Instant created = slot(Duration.ofDays(-20));
        Instant at = slot(Duration.ofDays(-3));
        UUID id = bookedAhead(owner, "scheduled", at, created);

        appointment(status(id, "no_show"), 200);
        assertThat(lastActivity(owner)).isEqualTo(created);

        appointment(status(id, "completed"), 200);
        assertThat(lastActivity(owner)).isEqualTo(at);

        appointment(status(id, to), 200);
        assertThat(lastActivity(owner)).isEqualTo(created);
    }

    @ParameterizedTest
    @ValueSource(strings = {"scheduled", "no_show"})
    void leavingCompletedKeepsTheActivityOfAnotherCompletedVisit(String to) throws Exception {
        UUID owner = client(business, "Leyla", null);
        Instant created = slot(Duration.ofDays(-20));
        Instant other = slot(Duration.ofDays(-5));
        bookedAhead(owner, "completed", other, created);
        UUID id = bookedAhead(owner, "scheduled", slot(Duration.ofDays(-3)), created);

        appointment(status(id, "completed"), 200);
        appointment(status(id, to), 200);

        assertThat(lastActivity(owner)).isEqualTo(other);
    }

    @ParameterizedTest
    @ValueSource(strings = {"scheduled", "no_show"})
    void leavingCompletedWorksWithoutAClient(String to) throws Exception {
        UUID id = row(business, null, "completed", slot(Duration.ofDays(-3)), 60);

        assertThat(appointment(status(id, to), 200).path("status").asText()).isEqualTo(to);
    }

    /** A past appointment created before its start; the client's activity is that creation. */
    private UUID bookedAhead(UUID client, String status, Instant startsAt, Instant createdAt) {
        UUID id = row(business, client, status, startsAt, 60);
        jdbc.update("UPDATE appointments SET created_at = ? WHERE id = ?", Timestamp.from(createdAt), id);
        jdbc.update("UPDATE clients SET last_activity_at = ? WHERE id = ?", Timestamp.from(createdAt), client);
        return id;
    }

    /** Idrak (QA) TECH-06: an appointment with a new client whose name has an invisible character → 400 format, no rows. */
    @Test
    void newClientNameWithInvisibleCharacterIsFormat() throws Exception {
        for (String name : List.of("Ay\u3164sel", "Ay\u200Bsel", "\u115FAysel", "Aysel\uFFA0", "Ay\u00ADsel", "Ay\u202Esel", "\u3164\u3164")) {
            JsonNode json = error(create(body(slot(Duration.ofDays(4))).replace("Aysel Məmmədova", name)), 400, "VALIDATION_ERROR");
            assertThat(json.path("details").path("fields").findValuesAsText("field")).as(name).containsExactly("client.name");
            assertThat(json.path("details").path("fields").findValuesAsText("code")).as(name).containsExactly("format");
        }
        assertThat(jdbc.queryForObject("SELECT count(*) FROM appointments WHERE business_id = ?", Integer.class, business)).isZero();
        assertThat(jdbc.queryForObject("SELECT count(*) FROM clients WHERE business_id = ?", Integer.class, business)).isZero();
    }
}
