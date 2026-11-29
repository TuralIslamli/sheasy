package app.sheasy.contract;

import static org.assertj.core.api.Assertions.assertThat;

import java.io.IOException;
import java.io.InputStream;
import java.io.UncheckedIOException;
import java.nio.charset.StandardCharsets;
import org.junit.jupiter.api.Test;

/** AC "CI step fails when the generated OpenAPI differs breakingly": the checker itself, on fixtures. */
class OpenApiContractCheckerTest {

    @Test
    void identicalImplementationPasses() {
        assertThat(OpenApiContractChecker.problems(fixture("spec.yaml"), fixture("generated-compatible.yaml"))).isEmpty();
    }

    @Test
    void notYetImplementedOperationsAreIgnored() {
        assertThat(OpenApiContractChecker.problems(fixture("spec.yaml"), fixture("generated-empty.yaml"))).isEmpty();
    }

    @Test
    void newRequiredParameterIsBreaking() {
        assertThat(OpenApiContractChecker.problems(fixture("spec.yaml"), fixture("generated-breaking.yaml")))
                .anySatisfy(problem -> assertThat(problem).startsWith("Breaking change"));
    }

    @Test
    void undocumentedOperationFails() {
        assertThat(OpenApiContractChecker.problems(fixture("spec.yaml"), fixture("generated-undocumented.yaml")))
                .contains("Undocumented operation: DELETE /v1/items");
    }

    private static String fixture(String name) {
        try (InputStream in = OpenApiContractCheckerTest.class.getResourceAsStream("/openapi/" + name)) {
            return new String(in.readAllBytes(), StandardCharsets.UTF_8);
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }
}
