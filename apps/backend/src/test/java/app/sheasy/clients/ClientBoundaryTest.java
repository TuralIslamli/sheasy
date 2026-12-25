package app.sheasy.clients;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;

import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/** CLIENT-01 boundary cases requested for QA (Idrak). Clients and appointments are inserted directly. */
class ClientBoundaryTest extends ClientsTestBase {

    private static final String URL = "/v1/clients";
    private static final ObjectMapper JSON = new ObjectMapper();

    @Autowired
    ClientResolver resolver;

    @Autowired
    PlatformTransactionManager transactionManager;

    // ───────────── helpers ─────────────

    MvcResult send(MockHttpServletRequestBuilder request) throws Exception {
        return mvc.perform(request.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)).andReturn();
    }

    MvcResult list(String... params) throws Exception {
        MockHttpServletRequestBuilder request = get(URL);
        for (int i = 0; i < params.length; i += 2) {
            request.param(params[i], params[i + 1]);
        }
        return send(request);
    }

    MvcResult patchClient(UUID id, String body) throws Exception {
        return send(patch(URL + "/" + id).contentType(MediaType.APPLICATION_JSON).content(body));
    }

    JsonNode ok(MvcResult result, String schema) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(200);
        return SpecSchemaContract.assertConforms(schema, content);
    }

    /** Also checks that the error body carries no internals (stack trace, SQL, index names). */
    JsonNode error(MvcResult result, int status, String code) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(status);
        assertThat(content).doesNotContain("Exception", "app.sheasy", "jackson", "\tat ", "SQL", "clients_business_phone_uq",
                "duplicate key");
        JsonNode json = ErrorResponseContract.assertConforms(content);
        assertThat(json.path("code").asText()).isEqualTo(code);
        return json;
    }

    void assertInvalid(MvcResult result, String field) throws Exception {
        List<String> fields = new ArrayList<>();
        error(result, 400, "VALIDATION_ERROR").path("details").path("fields").forEach(f -> fields.add(f.path("field").asText()));
        assertThat(fields).contains(field);
    }

    List<String> names(MvcResult result) throws Exception {
        List<String> names = new ArrayList<>();
        ok(result, "ClientPage").path("items").forEach(item -> names.add(item.path("name").asText()));
        return names;
    }

    static String json(Object value) {
        return JSON.valueToTree(value).toString();
    }

    String storedPhone(UUID id) {
        return jdbc.queryForObject("SELECT phone_number FROM clients WHERE id = ?", String.class, id);
    }

    // ───────────── page and size ─────────────

    @Test
    void sizeOneReturnsOneItemPerPageWithTheRealTotal() throws Exception {
        client(business, "Aydin", null, ago(Duration.ofDays(1)));
        client(business, "Bakir", null, ago(Duration.ofDays(2)));
        client(business, "Zaur", null, ago(Duration.ofDays(3)));

        assertThat(names(list("size", "1"))).containsExactly("Aydin");
        assertThat(names(list("size", "1", "page", "2"))).containsExactly("Zaur");
        JsonNode page = ok(list("size", "1", "page", "1"), "ClientPage");
        assertThat(page.path("items")).hasSize(1);
        assertThat(page.path("size").asInt()).isEqualTo(1);
        assertThat(page.path("totalItems").asInt()).isEqualTo(3);
    }

    @Test
    void aPageBeyondTheEndIsEmptyAndKeepsTheTotal() throws Exception {
        client(business, "Aydin", null, ago(Duration.ofDays(1)));
        client(business, "Bakir", null, ago(Duration.ofDays(2)));

        JsonNode beyond = ok(list("size", "2", "page", "5"), "ClientPage");
        assertThat(beyond.path("items")).isEmpty();
        assertThat(beyond.path("page").asInt()).isEqualTo(5);
        assertThat(beyond.path("totalItems").asInt()).isEqualTo(2);
        // The largest int page must not overflow the offset into a negative number or a 500.
        assertThat(ok(list("size", "100", "page", String.valueOf(Integer.MAX_VALUE)), "ClientPage").path("items")).isEmpty();
        assertInvalid(list("page", "2147483648"), "page");
        assertInvalid(list("size", "2147483648"), "size");
    }

    @Test
    void clientAppointmentsAcceptSizeOneAndHundredAndAPageBeyondTheEnd() throws Exception {
        UUID id = client(business, "Leyla", null, Instant.now());
        UUID newest = appointment(business, id, "scheduled", ago(Duration.ofDays(-1)), "10");
        appointment(business, id, "completed", ago(Duration.ofDays(1)), "10");

        JsonNode one = ok(send(get(URL + "/" + id + "/appointments").param("size", "1")), "AppointmentPage");
        assertThat(one.path("items")).hasSize(1);
        assertThat(one.path("items").get(0).path("id").asText()).isEqualTo(newest.toString());
        assertThat(one.path("totalItems").asInt()).isEqualTo(2);
        assertThat(ok(send(get(URL + "/" + id + "/appointments").param("size", "100")), "AppointmentPage").path("items")).hasSize(2);
        JsonNode beyond = ok(send(get(URL + "/" + id + "/appointments").param("page", "3")), "AppointmentPage");
        assertThat(beyond.path("items")).isEmpty();
        assertThat(beyond.path("totalItems").asInt()).isEqualTo(2);
    }

    // ───────────── query ─────────────

    @Test
    void queryOfSixtyAzerbaijaniLettersIsAcceptedAndSixtyOneIsNot() throws Exception {
        client(business, "Şəhla", null, Instant.now());

        assertThat(list("query", "ə".repeat(60)).getResponse().getStatus()).isEqualTo(200);
        assertThat(list("query", "1".repeat(60)).getResponse().getStatus()).isEqualTo(200);
        assertInvalid(list("query", "ə".repeat(61)), "query");
        assertInvalid(list("query", "1".repeat(61)), "query");
    }

    @Test
    void aQueryWithTwoDigitsSearchesOnlyTheName() throws Exception {
        client(business, "Leyla", "+994551212121", Instant.now());

        assertThat(names(list("query", "12"))).isEmpty();
        assertThat(names(list("query", "21"))).isEmpty();
        assertThat(names(list("query", "012"))).isEmpty(); // D-71: «12» after the leading 0 is dropped
        assertThat(names(list("query", "121"))).containsExactly("Leyla");
    }

    @Test
    void aDecomposedQueryFindsTheNfcName() throws Exception {
        client(business, "C\u00E9mile", "+994551112233", Instant.now());

        assertThat(names(list("query", "Ce\u0301m"))).containsExactly("C\u00E9mile");
        assertThat(names(list("query", "Ce\u0301mile 551"))).containsExactly("C\u00E9mile");
    }

    /** Rule 5, D-128: a query of letters and digits needs both the name and the phone digits. */
    @Test
    void aQueryOfLettersAndDigitsMatchesByNameAndByThePhoneDigits() throws Exception {
        client(business, "Leyla", "+994551112233", Instant.now());
        client(business, "Aysel", "+994709998877", Instant.now());
        client(business, "Aysel Quliyeva", "+994551212121", Instant.now());
        client(business, "Anna-Maria", "+994504445566", Instant.now());

        assertThat(names(list("query", "Aysel 551"))).containsExactly("Aysel Quliyeva");
        assertThat(names(list("query", "551 aysel"))).containsExactly("Aysel Quliyeva");
        assertThat(names(list("query", "Aysel (055) 121-21"))).containsExactly("Aysel Quliyeva");
        assertThat(names(list("query", "Anna-Maria 050 444"))).containsExactly("Anna-Maria");
        assertThat(names(list("query", "Leyla 999"))).isEmpty();
        assertThat(names(list("query", "Aysel 055"))).isEmpty(); // 2 digits: the whole query is matched against the name
        assertThat(names(list("query", "ley55"))).isEmpty();
        assertThat(names(list("query", "a7b0c9"))).isEmpty(); // name part «abc»
        assertThat(names(list("query", "ys709"))).containsExactly("Aysel");
    }

    /** CLIENT-01 AC (D-128) with the exact fixture of the spec; the page total counts the same filter. */
    @Test
    void mixedQueryAcceptanceFixture() throws Exception {
        client(business, "Leyla", "+994551112233", Instant.now());
        client(business, "Aysel", "+994707090909", Instant.now());
        client(business, "Aysel Quliyeva", "+994551212121", Instant.now());

        JsonNode page = ok(list("query", "Aysel 551"), "ClientPage");
        assertThat(page.path("items")).hasSize(1);
        assertThat(page.path("items").get(0).path("name").asText()).isEqualTo("Aysel Quliyeva");
        assertThat(page.path("totalItems").asInt()).isEqualTo(1);
        assertThat(names(list("query", "Leyla 999"))).isEmpty();
        assertThat(names(list("query", "a7b0c9"))).isEmpty();
        assertThat(names(list("query", "Aysel 055"))).isEmpty();
        assertThat(names(list("query", "Aysel"))).containsExactlyInAnyOrder("Aysel", "Aysel Quliyeva");
        assertThat(names(list("query", "551"))).containsExactlyInAnyOrder("Leyla", "Aysel Quliyeva");
    }

    @Test
    void mixedQueryNamePartIsCollapsedAndTrimmed() throws Exception {
        client(business, "Aysel Quliyeva", "+994551212121", Instant.now());

        assertThat(names(list("query", "  Aysel   Quliyeva   551 "))).containsExactly("Aysel Quliyeva");
        assertThat(names(list("query", "Aysel 551 Quliyeva"))).containsExactly("Aysel Quliyeva");
        assertThat(names(list("query", "Aysel +994 55 121"))).containsExactly("Aysel Quliyeva");
        assertThat(names(list("query", "-Aysel- 551"))).containsExactly("Aysel Quliyeva");
        assertThat(names(list("query", "QULIYEVA 121"))).containsExactly("Aysel Quliyeva");
        assertThat(names(list("query", "Quliyeva Aysel 551"))).isEmpty(); // substring, word order matters
    }

    @Test
    void mixedQueryWithAzerbaijaniLettersAndEscapedWildcards() throws Exception {
        client(business, "Şəhla Məmmədova", "+994501234567", Instant.now());

        assertThat(names(list("query", "məmmədova 0501"))).containsExactly("Şəhla Məmmədova");
        assertThat(names(list("query", "ə 234"))).containsExactly("Şəhla Məmmədova");
        assertThat(names(list("query", "Şəh_a 234"))).isEmpty();
        assertThat(names(list("query", "Şəh%a 234"))).isEmpty();
    }

    /** LIKE metacharacters in the name part of the AND branch are literal, so they do not match every name. */
    @Test
    void mixedQueryLikeMetacharactersAreLiteral() throws Exception {
        client(business, "Aysel Bəyli", "+994551112233", Instant.now());
        client(business, "Ab", "+994551212121", Instant.now());

        assertThat(names(list("query", "a%b 551"))).isEmpty();
        assertThat(names(list("query", "a_ 551"))).isEmpty();
        assertThat(names(list("query", "% 551"))).containsExactlyInAnyOrder("Aysel Bəyli", "Ab"); // no letter: OR by phone
        assertThat(names(list("query", "ab 551"))).containsExactly("Ab");
    }

    @Test
    void mixedQueryDoesNotSeeAnotherMastersClients() throws Exception {
        UUID other = createBusiness(createUser());
        client(other, "Aysel Quliyeva", "+994551212121", Instant.now());
        client(business, "Aysel", "+994551212121", Instant.now());

        assertThat(names(list("query", "Aysel 551"))).containsExactly("Aysel");
        assertThat(names(list("query", "Quliyeva 551"))).isEmpty();
    }

    /** Limits accepted by the PO for now (22.12, TECH-48). Update these assertions when the rule changes. */
    @Test
    void mixedQueryKnownLimits() throws Exception {
        client(business, "O'Neil", "+994551112233", Instant.now());
        client(business, "Aysel Quliyeva", "+994551212121", Instant.now());

        assertThat(names(list("query", "O'Neil 551"))).containsExactly("O'Neil");
        assertThat(names(list("query", "O\u2019Neil 551"))).containsExactly("O'Neil"); // curly apostrophe is folded (TECH-50)
        assertThat(names(list("query", "O\u2019Neil"))).containsExactly("O'Neil");
        assertThat(names(list("query", "Aysel, 551"))).isEmpty(); // a comma stays in the name part
        assertThat(names(list("query", "Aysel 055-121 Quliyeva"))).isEmpty(); // name part «Aysel - Quliyeva»
    }

    /** TECH-50: iOS Smart Punctuation apostrophes in the query are folded like in names (D-81). */
    @Test
    void curlyApostrophesInTheQueryFindAStraightOne() throws Exception {
        client(business, "O'Neil", null, Instant.now());

        assertThat(names(list("query", "O\u2019Neil"))).containsExactly("O'Neil");
        assertThat(names(list("query", "o\u2018neil"))).containsExactly("O'Neil");
        assertThat(names(list("query", "O\u02BCNeil"))).containsExactly("O'Neil");
    }

    /** TECH-50 + rule 5 OR: folding the apostrophe keeps the digits path; either the name or the phone digits match. */
    @Test
    void aCurlyApostropheInAMixedQueryIsFoldedAndBothPartsMustMatch() throws Exception {
        client(business, "D'Artagnan 2", "+994701112233", Instant.now());
        client(business, "Aysel", "+994555667788", Instant.now());

        assertThat(names(list("query", "d\u2019artagnan 2"))).containsExactly("D'Artagnan 2"); // 1 digit: name only
        assertThat(names(list("query", "D\u2019Art 556"))).isEmpty(); // D-128: digits match Aysel, the name part does not
        assertThat(names(list("query", "D\u2019Artagnan 111"))).containsExactly("D'Artagnan 2"); // name and phone digits both match
    }

    // ───────────── PATCH ─────────────

    @Test
    void aPhoneClearedByPatchCanBeTakenByAnotherClient() throws Exception {
        String phone = "+994551112233";
        UUID leyla = client(business, "Leyla", phone, Instant.now());
        UUID aysel = client(business, "Aysel", null, Instant.now());

        ok(patchClient(leyla, "{\"phoneNumber\":null}"), "Client");
        JsonNode taken = ok(patchClient(aysel, "{\"phoneNumber\":\"" + phone + "\"}"), "Client");

        assertThat(taken.path("phoneNumber").asText()).isEqualTo(phone);
        assertThat(storedPhone(leyla)).isNull();
        // The number now belongs to Aysel: an appointment with it links to her, and Leyla cannot take it back.
        UUID linked = new TransactionTemplate(transactionManager).execute(s -> resolver.findOrCreate(business, "Leyla", phone));
        assertThat(linked).isEqualTo(aysel);
        JsonNode conflict = error(patchClient(leyla, "{\"phoneNumber\":\"" + phone + "\"}"), 409, "CLIENT_PHONE_EXISTS");
        assertThat(conflict.path("details").path("clientId").asText()).isEqualTo(aysel.toString());
    }

    @Test
    void aPhoneClearedByPatchGivesANewClientOnTheNextAppointment() throws Exception {
        String phone = "+994551112233";
        UUID leyla = client(business, "Leyla", phone, Instant.now());

        ok(patchClient(leyla, "{\"phoneNumber\":null}"), "Client");
        UUID created = new TransactionTemplate(transactionManager).execute(s -> resolver.findOrCreate(business, "Leyla M.", phone));

        assertThat(created).isNotEqualTo(leyla);
        assertThat(storedPhone(created)).isEqualTo(phone);
        assertThat(storedPhone(leyla)).isNull();
    }

    @Test
    void aDecomposedNameIsStoredInNfc() throws Exception {
        UUID id = client(business, "Leyla", null, Instant.now());

        assertThat(ok(patchClient(id, "{\"name\":" + json("Ce\u0301mile") + "}"), "Client").path("name").asText())
                .isEqualTo("C\u00E9mile");
        assertThat(jdbc.queryForObject("SELECT name FROM clients WHERE id = ?", String.class, id)).isEqualTo("C\u00E9mile");
    }

    /** release-1 §6.11 rule 9: the 2–60 limit counts code points after NFC. */
    @Test
    void nameLengthIsCountedAfterNfc() throws Exception {
        UUID id = client(business, "Leyla", null, Instant.now());

        assertThat(ok(patchClient(id, "{\"name\":" + json("S\u0327e\u0301") + "}"), "Client").path("name").asText())
                .isEqualTo("\u015E\u00E9");
        String sixty = "a".repeat(59) + "\u00E9";
        assertThat(ok(patchClient(id, "{\"name\":" + json("a".repeat(59) + "e\u0301") + "}"), "Client").path("name").asText())
                .isEqualTo(sixty);
        assertInvalid(patchClient(id, "{\"name\":" + json("a".repeat(60) + "e\u0301") + "}"), "name");
        assertInvalid(patchClient(id, "{\"name\":" + json("e\u0301") + "}"), "name"); // one letter after NFC
    }

    @Test
    void nonBreakingSpacesInTheNameAreNormalizedLikeSpaces() throws Exception {
        UUID id = client(business, "Leyla", null, Instant.now());

        assertThat(ok(patchClient(id, "{\"name\":" + json("Leyla Məmmədova") + "}"), "Client").path("name").asText())
                .isEqualTo("Leyla Məmmədova");
        assertThat(ok(patchClient(id, "{\"name\":" + json(" Aysel  Quliyeva ") + "}"), "Client")
                .path("name").asText()).isEqualTo("Aysel Quliyeva");
        assertThat(ok(patchClient(id, "{\"name\":" + json(" Şəhla ") + "}"), "Client").path("name").asText())
                .isEqualTo("Şəhla");
        assertInvalid(patchClient(id, "{\"name\":" + json("  ") + "}"), "name");
        assertInvalid(patchClient(id, "{\"name\":" + json(" A ") + "}"), "name");
        assertThat(jdbc.queryForObject("SELECT name FROM clients WHERE id = ?", String.class, id)).isEqualTo("Şəhla");
        assertThat(names(list("query", "şəh"))).containsExactly("Şəhla");
    }

    @Test
    void notesOfExactlyThousandCharactersAreCountedAsCharactersNotBytes() throws Exception {
        UUID id = client(business, "Leyla", null, Instant.now());
        String emoji = new String(Character.toChars(0x1F485)); // 💅, two UTF-16 units

        assertThat(ok(patchClient(id, "{\"notes\":" + json("ə".repeat(1000)) + "}"), "Client").path("notes").asText())
                .isEqualTo("ə".repeat(1000));
        assertThat(ok(patchClient(id, "{\"notes\":" + json(emoji.repeat(1000)) + "}"), "Client").path("notes").asText())
                .isEqualTo(emoji.repeat(1000));
        assertThat(jdbc.queryForObject("SELECT char_length(notes) FROM clients WHERE id = ?", Integer.class, id)).isEqualTo(1000);
        assertInvalid(patchClient(id, "{\"notes\":" + json("ə".repeat(1001)) + "}"), "notes");
        assertInvalid(patchClient(id, "{\"notes\":" + json(emoji.repeat(1001)) + "}"), "notes");
        assertThat(ok(patchClient(id, "{\"notes\":\"\"}"), "Client").path("notes").asText()).isEmpty();
    }

    /** TECH-10: U+0000 was a 500 (PostgreSQL rejects it); every control character except tab, CR, LF is a 400. */
    @Test
    void controlCharactersInNotesNameAndQueryAre400ButLineBreaksAreKept() throws Exception {
        UUID id = client(business, "Leyla", null, Instant.now());

        assertInvalid(patchClient(id, "{\"notes\":\"a\\u0000b\"}"), "notes");
        assertInvalid(patchClient(id, "{\"notes\":\"a\\u001bb\"}"), "notes");
        assertInvalid(patchClient(id, "{\"name\":\"Ley\\u0000la\"}"), "name");
        assertInvalid(list("query", "Ley\u0000"), "query");
        assertInvalid(list("query", "Ley\u0007"), "query");
        assertThat(ok(patchClient(id, "{\"notes\":\"line 1\\r\\nline 2\\tend\"}"), "Client").path("notes").asText())
                .isEqualTo("line 1\r\nline 2\tend");
    }

    /** TECH-06: client names reject invisible characters like the master's name; notes keep U+200D (emoji sequences). */
    @Test
    void invisibleCharactersInNameAre400ButZwjEmojiInNotesIsKept() throws Exception {
        UUID id = client(business, "Leyla", null, Instant.now());

        assertInvalid(patchClient(id, "{\"name\":\"Ley\\u200Bla\"}"), "name");
        assertInvalid(patchClient(id, "{\"name\":\"Ley\\u3164la\"}"), "name");
        String family = "\uD83D\uDC69\u200D\uD83D\uDC67"; // 👩‍👧
        assertThat(ok(patchClient(id, "{\"notes\":" + json(family) + "}"), "Client").path("notes").asText()).isEqualTo(family);
        assertThat(jdbc.queryForObject("SELECT name FROM clients WHERE id = ?", String.class, id)).isEqualTo("Leyla");
    }

    /** Idrak (QA) TECH-06: PATCH client name with any invisible character → 400 with code format, name unchanged. */
    @Test
    void invisibleCharactersInClientNameAreFormat() throws Exception {
        UUID id = client(business, "Leyla", null, Instant.now());
        for (String name : List.of("Ay\u3164sel", "Ay\u200Bsel", "\u115FAysel", "Aysel\uFFA0", "Ay\u00ADsel", "Ay\u202Esel", "\u3164\u3164")) {
            MvcResult result = patchClient(id, "{\"name\":" + json(name) + "}");
            assertInvalid(result, "name");
            assertThat(JSON.readTree(result.getResponse().getContentAsString()).path("details").path("fields")
                    .findValuesAsText("code")).as(name).containsExactly("format");
        }
        assertThat(jdbc.queryForObject("SELECT name FROM clients WHERE id = ?", String.class, id)).isEqualTo("Leyla");
    }

    // ───────────── list ─────────────

    /** Rule 4 tie-break «name asc»: an Azerbaijani master expects alphabetical order regardless of case. */
    @Test
    void clientsWithTheSameLastActivityAreSortedAlphabeticallyByName() throws Exception {
        Instant same = ago(Duration.ofDays(1));
        for (String name : List.of("Zaur", "Ələkbər", "aysel", "Çingiz", "Bakir")) {
            client(business, name, null, same);
        }

        assertThat(names(list())).containsExactly("aysel", "Bakir", "Çingiz", "Ələkbər", "Zaur");
    }

    /** TECH-07: the Azerbaijani alphabet A B C Ç D E Ə F G Ğ H X I İ J K Q L M N O Ö P R S Ş T U Ü V Y Z (ICU «az»). */
    @Test
    void namesFollowTheAzerbaijaniAlphabet() throws Exception {
        Instant same = ago(Duration.ofDays(1));
        List<String> alphabet = List.of("Cavid", "Çinarə", "Elvin", "Əli", "Gülnar", "Ğalib", "Hüseyn", "Xəyal", "Ilqar",
                "İlkin", "Kamal", "Qasım", "Oruc", "Ömər", "Samir", "Şamil", "Ulvi", "Ülviyyə", "Zaur");
        for (String name : alphabet.reversed()) {
            client(business, name, null, same);
        }

        assertThat(names(list("size", "50"))).containsExactlyElementsOf(alphabet);
    }

    /** D-70: the name search ignores case and Azerbaijani letters, in both directions. */
    @Test
    void nameSearchFoldsAzerbaijaniLettersAndCase() throws Exception {
        Instant now = Instant.now();
        client(business, "Məmmədova Ülkər", null, now);
        client(business, "Işıq Çələbi", null, now);
        client(business, "Ağa Şöhrət", null, now);
        client(business, "memmedova ulker", null, now);

        assertThat(names(list("query", "memmedova"))).containsExactlyInAnyOrder("Məmmədova Ülkər", "memmedova ulker");
        assertThat(names(list("query", "MƏMMƏDOVA ÜLKƏR"))).containsExactlyInAnyOrder("Məmmədova Ülkər", "memmedova ulker");
        assertThat(names(list("query", "isiq"))).containsExactly("Işıq Çələbi");
        assertThat(names(list("query", "İŞIQ"))).containsExactly("Işıq Çələbi");
        assertThat(names(list("query", "celebi"))).containsExactly("Işıq Çələbi");
        assertThat(names(list("query", "aga sohret"))).containsExactly("Ağa Şöhrət");
        assertThat(names(list("query", "ğa ş"))).containsExactly("Ağa Şöhrət");
        assertThat(names(list("query", "ı_"))).isEmpty(); // _ is still a literal after folding
    }

    /** TECH-07 QA: Cyrillic names are still found case-insensitively and sorted alphabetically (no transliteration). */
    @Test
    void cyrillicNamesAreFoundIgnoringCaseAndSortedAlphabetically() throws Exception {
        Instant same = ago(Duration.ofDays(1));
        for (String name : List.of("Яна", "борис", "Анна Иванова", "Ёлка")) {
            client(business, name, null, same);
        }

        assertThat(names(list("query", "ИВАН"))).containsExactly("Анна Иванова");
        assertThat(names(list("query", "Борис"))).containsExactly("борис");
        assertThat(names(list("query", "ёлка"))).containsExactly("Ёлка");
        assertThat(names(list("query", "ivan"))).isEmpty(); // D-70 folds AZ letters only, Cyrillic is not transliterated
        assertThat(names(list())).containsExactly("Анна Иванова", "борис", "Ёлка", "Яна");
    }

    /** TECH-07 QA: random mixed case and folded wildcards; % and _ stay literal after az_fold. */
    @Test
    void mixedCaseAndWildcardsAfterFolding() throws Exception {
        Instant now = Instant.now();
        client(business, "Gülşən 50%", null, now);
        client(business, "Gulsen 500", null, now);
        client(business, "Ə_li", null, now);
        client(business, "Əxli", null, now);

        assertThat(names(list("query", "gÜlŞƏn"))).containsExactlyInAnyOrder("Gülşən 50%", "Gulsen 500");
        assertThat(names(list("query", "ŞƏN 50%"))).containsExactly("Gülşən 50%");
        assertThat(names(list("query", "e_"))).containsExactly("Ə_li");
        assertThat(names(list("query", "%"))).containsExactly("Gülşən 50%");
    }

    @Test
    void aClientWithoutAppointmentsIsListedWithZeroTotalsAndNullDates() throws Exception {
        UUID busy = client(business, "Busy", null, ago(Duration.ofDays(1)));
        appointment(business, busy, "completed", ago(Duration.ofDays(2)), "20");
        client(business, "Quiet", null, ago(Duration.ofDays(3)));

        JsonNode items = ok(list(), "ClientPage").path("items");

        assertThat(items).hasSize(2);
        JsonNode quiet = items.get(1);
        assertThat(quiet.path("name").asText()).isEqualTo("Quiet");
        assertThat(quiet.path("visitsCount").asInt()).isZero();
        assertThat(quiet.path("totalSpentAmount").asText()).isEqualTo("0.00");
        assertThat(quiet.path("currency").asText()).isEqualTo("AZN");
        assertThat(quiet.path("lastVisitAt").isNull()).isTrue();
        assertThat(quiet.path("nextAppointmentAt").isNull()).isTrue();
        assertThat(items.get(0).path("visitsCount").asInt()).isEqualTo(1);
    }

    @Test
    void aCancelledFutureAppointmentIsNotTheNextAppointment() throws Exception {
        UUID id = client(business, "Leyla", null, Instant.now());
        Instant scheduled = ago(Duration.ofDays(-3));
        appointment(business, id, "cancelled", ago(Duration.ofDays(-1)), "10");
        appointment(business, id, "no_show", ago(Duration.ofDays(-2)), "10");
        appointment(business, id, "scheduled", scheduled, "10");
        UUID onlyCancelled = client(business, "Aysel", null, Instant.now());
        appointment(business, onlyCancelled, "cancelled", ago(Duration.ofDays(-1)), "10");

        JsonNode leyla = ok(send(get(URL + "/" + id)), "Client");
        assertThat(Instant.parse(leyla.path("nextAppointmentAt").asText())).isEqualTo(scheduled);
        assertThat(leyla.path("visitsCount").asInt()).isZero();
        JsonNode aysel = ok(send(get(URL + "/" + onlyCancelled)), "Client");
        assertThat(aysel.path("nextAppointmentAt").isNull()).isTrue();
        assertThat(aysel.path("totalSpentAmount").asText()).isEqualTo("0.00");
    }

    @Test
    void notFoundAndConflictBodiesCarryNoInternals() throws Exception {
        UUID leyla = client(business, "Leyla", "+994551112233", Instant.now());
        client(business, "Aysel", "+994709998877", Instant.now());

        error(patchClient(leyla, "{\"phoneNumber\":\"+994709998877\"}"), 409, "CLIENT_PHONE_EXISTS");
        error(send(get(URL + "/" + UUID.randomUUID())), 404, "NOT_FOUND");
        error(patchClient(leyla, "{\"notes\":"), 400, "VALIDATION_ERROR");
        assertThat(jdbc.queryForObject("SELECT last_activity_at FROM clients WHERE id = ?", Timestamp.class, leyla)).isNotNull();
    }
}
