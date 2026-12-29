package app.sheasy.supporttools;

import static org.assertj.core.api.Assertions.assertThat;
import static org.junit.jupiter.api.Assumptions.assumeTrue;

import java.io.IOException;
import java.net.ServerSocket;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.attribute.PosixFilePermissions;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

/**
 * Docker-free test of {@code scripts/sheasy-support} (specs/support-tools.md §2.5; AC S-SEC-1d, S-SEC-1e, S-CORE-3).
 * A fake {@code curl} first on {@code PATH} records its arguments and stdin, so the test sees exactly what would be sent
 * and whether anything was sent at all. The «backend not reachable» case uses the real curl against a closed port.
 */
class SupportScriptTest {

    static final Path SCRIPT = Path.of("scripts/sheasy-support").toAbsolutePath();
    static final String USER = "3f0c6a52-1b2c-4d3e-8f40-123456789abc";
    static final String EMAIL = "Aysel.Mammadova@Example.az";

    @TempDir
    Path dir;

    @BeforeEach
    void fakeCurl() throws IOException {
        assumeTrue(Files.isExecutable(Path.of("/bin/bash")), "bash is required");
        Path bin = Files.createDirectories(dir.resolve("bin"));
        Path curl = bin.resolve("curl");
        Files.writeString(curl, """
                #!/usr/bin/env bash
                printf '%s\\n' "$@" > "$FAKE_DIR/args"
                cat > "$FAKE_DIR/body"
                printf '%s\\n%s' "$FAKE_BODY" "$FAKE_STATUS"
                """);
        Files.setPosixFilePermissions(curl, PosixFilePermissions.fromString("rwx------"));
    }

    record Run(int exit, String out, String err) {
    }

    private Run run(String stdin, Map<String, String> env, String... args) throws Exception {
        List<String> command = new ArrayList<>(List.of("bash", SCRIPT.toString()));
        command.addAll(List.of(args));
        ProcessBuilder builder = new ProcessBuilder(command);
        builder.environment().put("PATH", dir.resolve("bin") + ":" + System.getenv("PATH"));
        builder.environment().put("FAKE_DIR", dir.toString());
        builder.environment().put("FAKE_BODY", "{\"userId\":\"" + USER + "\"}");
        builder.environment().put("FAKE_STATUS", "200");
        builder.environment().putAll(env);
        Process process = builder.start();
        try (var in = process.getOutputStream()) {
            in.write(stdin.getBytes(StandardCharsets.UTF_8));
        } catch (IOException exitedBeforeReading) {
            // A usage error exits before reading stdin; the pipe is then closed (flaky "Broken pipe" / "Stream closed").
        }
        assertThat(process.waitFor(30, TimeUnit.SECONDS)).isTrue();
        return new Run(process.exitValue(), new String(process.getInputStream().readAllBytes(), StandardCharsets.UTF_8),
                new String(process.getErrorStream().readAllBytes(), StandardCharsets.UTF_8));
    }

    private boolean sent() {
        return Files.exists(dir.resolve("args"));
    }

    private String args() throws IOException {
        return Files.readString(dir.resolve("args"));
    }

    private String body() throws IOException {
        return Files.readString(dir.resolve("body"));
    }

    /** S-CORE-3: exit 0 on 2xx; the email is in the body on stdin, never in curl's arguments (so never in {@code ps}). */
    @Test
    void findEmailSendsTheEmailOnlyOnStdin() throws Exception {
        Run run = run("  " + EMAIL + " \n", Map.of(), "find-email", "--actor", "tural", "--ticket", "2027-001");

        assertThat(run.exit()).isZero();
        assertThat(run.out()).endsWith("OK\n");
        assertThat(body()).isEqualTo("{\"mode\":\"email\",\"email\":\"" + EMAIL + "\"}");
        assertThat(args()).doesNotContain(EMAIL).doesNotContain("Aysel")
                .contains("http://127.0.0.1:8081/internal/support/v1/accounts/search")
                .contains("X-Support-Actor: tural").contains("X-Support-Ticket: 2027-001")
                .contains("--noproxy").contains("--data-binary\n@-");
        assertThat(run.out() + run.err()).doesNotContain(EMAIL);
    }

    /** S-CORE-3: exit 1 on an error response, with its code. */
    @Test
    void errorResponseExitsOne() throws Exception {
        Run run = run(EMAIL + "\n", Map.of("FAKE_STATUS", "404", "FAKE_BODY", "{\"code\":\"NOT_FOUND\",\"message\":\"x\"}"),
                "find-email", "--actor", "tural", "--ticket", "2027-001");

        assertThat(run.exit()).isEqualTo(1);
        assertThat(run.out()).endsWith("ERROR NOT_FOUND\n");
    }

    /** S-CORE-3: usage errors exit 2 and send nothing. */
    @ParameterizedTest
    @ValueSource(strings = {"find-email --actor tural", "find-email --ticket 2027-001", "find-email --actor Tural --ticket 2027-001",
            "find-email --actor tural --ticket 2027-7", "revoke-sessions --actor tural --ticket 2027-001",
            "revoke-sessions --actor tural --ticket 2027-001 --user 3F0C6A52-1B2C-4D3E-8F40-123456789ABC",
            "unknown --actor tural --ticket 2027-001", "find-email --actor tural --ticket 2027-001 extra", ""})
    void usageErrorExitsTwoAndSendsNothing(String args) throws Exception {
        Run run = run(EMAIL + "\n", Map.of(), args.isEmpty() ? new String[0] : args.split(" "));

        assertThat(run.exit()).isEqualTo(2);
        assertThat(sent()).isFalse();
    }

    /** S-CORE-3: exit 3 when the support port is closed (real curl). */
    @Test
    void closedPortExitsThree() throws Exception {
        int closed;
        try (ServerSocket socket = new ServerSocket(0)) {
            closed = socket.getLocalPort();
        }
        Files.delete(dir.resolve("bin/curl"));

        Run run = run("", Map.of("SUPPORT_PORT", Integer.toString(closed)),
                "revoke-sessions", "--actor", "tural", "--ticket", "2027-001", "--user", USER);

        assertThat(run.exit()).isEqualTo(3);
    }

    /** Leyla #177: SUPPORT_PORT must be a number, so it cannot change the URL (host, path, userinfo). */
    @ParameterizedTest
    @ValueSource(strings = {"8081@evil.example", "evil.example", "8081/x", "123456", "-1", " 8081"})
    void nonNumericSupportPortExitsTwoAndSendsNothing(String port) throws Exception {
        Run run = run("", Map.of("SUPPORT_PORT", port), "revoke-sessions", "--actor", "tural", "--ticket", "2027-001",
                "--user", USER);

        assertThat(run.exit()).isEqualTo(2);
        assertThat(sent()).isFalse();
    }

    /** Leyla #177: curl gets -q first, so ~/.curlrc (e.g. a proxy or an extra header) is never read. */
    @Test
    void curlIgnoresConfigFiles() throws Exception {
        run("", Map.of(), "revoke-sessions", "--actor", "tural", "--ticket", "2027-001", "--user", USER);

        assertThat(args()).startsWith("-q\n");
    }

    /** S-SEC-1d. */
    @ParameterizedTest
    @ValueSource(strings = {"a\"b@example.az", "a\\b@example.az", "a b@example.az", "a\u0001b@example.az", "a\tb@example.az",
            "ab@example", "@example.az", "ab@exa\"mple.az", "ab@example.az\",\"x\":\"y"})
    void emailWithUnsafeCharactersExitsTwoAndSendsNothing(String email) throws Exception {
        Run run = run(email + "\n", Map.of(), "find-email", "--actor", "tural", "--ticket", "2027-001");

        assertThat(run.exit()).isEqualTo(2);
        assertThat(sent()).isFalse();
    }

    @Test
    void emailLongerThan254ExitsTwo() throws Exception {
        Run run = run("a".repeat(250) + "@x.az\n", Map.of(), "find-email", "--actor", "tural", "--ticket", "2027-001");

        assertThat(run.exit()).isEqualTo(2);
        assertThat(sent()).isFalse();
    }

    /** S-SEC-1e. */
    @Test
    void changeEmailWithTwoDifferentEntriesExitsTwo() throws Exception {
        Run run = run("a@example.az\nb@example.az\n", Map.of(), "change-email", "--actor", "tural", "--ticket", "2027-001",
                "--user", USER);

        assertThat(run.exit()).isEqualTo(2);
        assertThat(run.err()).contains("Emails do not match");
        assertThat(sent()).isFalse();
    }

    @Test
    void changeEmailComparesAfterTrimAndIgnoringCase() throws Exception {
        Run run = run(" " + EMAIL + "\n" + EMAIL.toLowerCase() + " \n", Map.of(), "change-email", "--actor", "tural",
                "--ticket", "2027-001", "--user", USER, "--confirm");

        assertThat(run.exit()).isZero();
        assertThat(body()).isEqualTo("{\"newEmail\":\"" + EMAIL + "\",\"confirm\":true}");
        assertThat(args()).doesNotContain(EMAIL).contains("/accounts/" + USER + "/change-email");
    }

    @ParameterizedTest
    @ValueSource(strings = {"+994501234567:0", "0501234567:2", "+994 50 123 45 67:2", "+9945012345678:2"})
    void phoneIsCheckedBeforeSending(String phoneAndExit) throws Exception {
        String[] parts = phoneAndExit.split(":");
        Run run = run(parts[0] + "\n", Map.of(), "find-phone", "--actor", "tural", "--ticket", "2027-001");

        assertThat(run.exit()).isEqualTo(Integer.parseInt(parts[1]));
        assertThat(sent()).isEqualTo(parts[1].equals("0"));
        if (sent()) {
            assertThat(args()).doesNotContain(parts[0]);
        }
    }

    /** SUP-T6: the phone goes to curl on stdin only. */
    @Test
    void clearPhoneSendsThePhoneOnlyOnStdin() throws Exception {
        Run run = run("+994501234567\n", Map.of(), "clear-phone", "--actor", "tural", "--ticket", "2027-001", "--user", USER,
                "--confirm");

        assertThat(run.exit()).isZero();
        assertThat(body()).isEqualTo("{\"phone\":\"+994501234567\",\"confirm\":true}");
        assertThat(args()).doesNotContain("+994501234567").contains("/accounts/" + USER + "/clear-contact-phone");
        assertThat(run.out() + run.err()).doesNotContain("+994501234567");
    }

    /** §2.5 rule 5 / §2.4 rule 6: without --confirm the command is a preview. */
    @Test
    void changingCommandWithoutConfirmIsPreview() throws Exception {
        Run preview = run("", Map.of(), "revoke-sessions", "--actor", "tural", "--ticket", "2027-001", "--user", USER);

        assertThat(preview.exit()).isZero();
        assertThat(body()).isEqualTo("{\"confirm\":false}");
        assertThat(preview.out()).contains("PREVIEW — nothing changed. Repeat with --confirm.");

        Run confirmed = run("", Map.of(), "delete-account", "--actor", "tural", "--ticket", "2027-001", "--user", USER,
                "--confirm");
        assertThat(confirmed.exit()).isZero();
        assertThat(body()).isEqualTo("{\"confirm\":true}");
        assertThat(args()).contains("/accounts/" + USER + "/delete");
        assertThat(confirmed.out()).doesNotContain("PREVIEW");
    }

    @Test
    void slugIsArgumentButStillChecked() throws Exception {
        assertThat(run("", Map.of(), "find-slug", "Usta-Aysel", "--actor", "tural", "--ticket", "2027-001").exit()).isZero();
        assertThat(body()).isEqualTo("{\"mode\":\"slug\",\"slug\":\"usta-aysel\"}");

        Files.delete(dir.resolve("args"));
        assertThat(run("", Map.of(), "find-slug", "us\"ta", "--actor", "tural", "--ticket", "2027-001").exit()).isEqualTo(2);
        assertThat(sent()).isFalse();
    }

    /** SUP-T1: find-masked lower-cases its inputs and builds the body of §3.1. */
    @Test
    void findMaskedSendsTheWindow() throws Exception {
        Run run = run("N\nMail.RU\n2027-01-01T10:00Z\n2027-01-02T10:00:00Z\n", Map.of(), "find-masked", "--actor",
                "tural", "--ticket", "2027-001");

        assertThat(run.exit()).isZero();
        assertThat(body()).isEqualTo("{\"mode\":\"masked\",\"firstChar\":\"n\",\"domain\":\"mail.ru\","
                + "\"changedFrom\":\"2027-01-01T10:00Z\",\"changedTo\":\"2027-01-02T10:00:00Z\"}");
    }
}
