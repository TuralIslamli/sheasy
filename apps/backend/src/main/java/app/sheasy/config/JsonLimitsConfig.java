package app.sheasy.config;

import org.springframework.boot.jackson.autoconfigure.JsonFactoryBuilderCustomizer;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import tools.jackson.core.StreamReadConstraints;

/**
 * TECH-04 (Leyla PROFILE-01 F-1): Jackson reads up to ~20M characters of a string by default. Every JSON request
 * body of the API is capped at 256 KB: the largest legitimate body is far below it. The limit is on the document
 * (checked per read buffer, so it is not byte-exact), which also bounds any single string. Over the limit Jackson
 * throws a {@code StreamConstraintsException}, which becomes {@code 400 VALIDATION_ERROR} in the existing handler for
 * unreadable bodies. It applies to the chunked bodies too (the parser counts the bytes it reads).
 */
@Configuration(proxyBeanMethods = false)
public class JsonLimitsConfig {

    public static final long MAX_JSON_DOCUMENT_BYTES = 256 * 1024;

    @Bean
    JsonFactoryBuilderCustomizer jsonDocumentLengthLimit() {
        return builder -> builder.streamReadConstraints(
                StreamReadConstraints.builder().maxDocumentLength(MAX_JSON_DOCUMENT_BYTES).build());
    }
}
