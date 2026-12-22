package app.sheasy.common.logging;

import static org.assertj.core.api.Assertions.assertThat;

import ch.qos.logback.classic.LoggerContext;
import ch.qos.logback.classic.joran.JoranConfigurator;
import ch.qos.logback.core.joran.spi.JoranException;
import ch.qos.logback.core.status.Status;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Iterator;
import java.util.List;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import org.junit.jupiter.api.Test;

/**
 * logback-spring.xml is parsed without any WARN / ERROR status (Leyla TECH-01 review п.2): an element that logback ignores
 * (e.g. a renamed decorator after a library upgrade) fails here instead of silently disabling log masking.
 * Also checks that the sensitive field list of the XML and of {@link MaskingMessageJsonProvider} are the same
 * (Idrak AUTH-00 QA note 2).
 */
class LogbackConfigurationTest {

    private static final String CONFIG = "/logback-spring.xml";

    @Test
    void logbackConfigurationHasNoWarningsOrErrors() throws Exception {
        assertThat(problems(resource().openStream())).isEmpty();
    }

    @Test
    void detectorReportsIgnoredElements() throws Exception {
        // Self-check of the test: an unknown element inside the encoder must be reported.
        String broken = read().replace("<providers>", "<unknownMaskingElement/>\n<providers>");
        assertThat(problems(new ByteArrayInputStream(broken.getBytes(StandardCharsets.UTF_8)))).isNotEmpty();
    }

    @Test
    void sensitiveFieldsMatchLogbackPaths() throws Exception {
        Matcher paths = Pattern.compile("<paths>([^<]*)</paths>").matcher(read());
        assertThat(paths.find()).as("<paths> in logback-spring.xml").isTrue();
        assertThat(Arrays.stream(paths.group(1).split(",")).map(String::trim).toList())
                .containsExactlyInAnyOrderElementsOf(MaskingMessageJsonProvider.SENSITIVE_FIELDS);
    }

    @Test
    void sensitiveFieldsIncludeProfile06Additions() {
        assertThat(MaskingMessageJsonProvider.SENSITIVE_FIELDS).contains("address", "email", "newEmail", "idToken", "identityToken",
                "authorizationCode", "rawNonce", "apple_refresh_token_enc", "deviceId");
    }

    private static List<String> problems(InputStream config) throws JoranException {
        LoggerContext context = new LoggerContext();
        JoranConfigurator configurator = new JoranConfigurator();
        configurator.setContext(context);
        try (config) {
            configurator.doConfigure(config);
        } catch (IOException e) {
            throw new IllegalStateException(e);
        }
        List<String> problems = new ArrayList<>();
        context.getStatusManager().getCopyOfStatusList().forEach(status -> collect(status, problems));
        context.stop();
        return problems;
    }

    private static void collect(Status status, List<String> problems) {
        if (status.getLevel() >= Status.WARN) {
            problems.add(status.getMessage());
        }
        Iterator<Status> children = status.iterator();
        while (children != null && children.hasNext()) {
            collect(children.next(), problems);
        }
    }

    private static URL resource() {
        URL url = LogbackConfigurationTest.class.getResource(CONFIG);
        assertThat(url).as(CONFIG + " on the classpath").isNotNull();
        return url;
    }

    private static String read() throws IOException {
        try (InputStream in = resource().openStream()) {
            return new String(in.readAllBytes(), StandardCharsets.UTF_8);
        }
    }
}
