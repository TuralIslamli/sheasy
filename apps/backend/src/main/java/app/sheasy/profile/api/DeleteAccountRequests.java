package app.sheasy.profile.api;

import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.regex.Pattern;

/**
 * {@code DeleteAccountRequest} (PROFILE-04 rule 1a): exactly one variant, no unknown fields. Parsed by hand because
 * Bean Validation cannot express «one of two field sets» and unknown JSON fields are ignored by the shared mapper.
 */
final class DeleteAccountRequests {

    private static final Set<String> CODE = Set.of("challengeId", "code");
    private static final Set<String> APPLE = Set.of("appleIdentityToken", "authorizationCode", "rawNonce");
    private static final Pattern SIX_DIGITS = Pattern.compile("^[0-9]{6}$");

    private DeleteAccountRequests() {
    }

    /** @return {@link DeleteAccountByCodeRequest} or {@link DeleteAccountByAppleRequest}; else {@code 400 VALIDATION_ERROR} */
    static Record parse(Map<String, Object> body) {
        RequestErrors.Fields errors = new RequestErrors.Fields();
        Set<String> names = body == null ? Set.of() : body.keySet();
        boolean code = names.stream().anyMatch(CODE::contains);
        boolean apple = names.stream().anyMatch(APPLE::contains);
        if (code == apple || !(code ? CODE : APPLE).containsAll(names)) {
            throw errors.toException(); // both, neither or unknown fields
        }
        if (code) {
            UUID challengeId = null;
            String id = string(body, "challengeId", 0, Integer.MAX_VALUE, errors);
            if (id != null) {
                try {
                    challengeId = UUID.fromString(id);
                } catch (IllegalArgumentException e) {
                    errors.add("challengeId", "format");
                }
            }
            String otp = string(body, "code", 0, Integer.MAX_VALUE, errors);
            if (otp != null && !SIX_DIGITS.matcher(otp).matches()) {
                errors.add("code", "pattern");
            }
            if (!errors.isEmpty()) {
                throw errors.toException();
            }
            return new DeleteAccountByCodeRequest(challengeId, otp);
        }
        String token = string(body, "appleIdentityToken", 0, 4096, errors);
        String authorizationCode = string(body, "authorizationCode", 0, 1024, errors);
        String rawNonce = string(body, "rawNonce", 32, 128, errors);
        if (!errors.isEmpty()) {
            throw errors.toException();
        }
        return new DeleteAccountByAppleRequest(token, authorizationCode, rawNonce);
    }

    /** A required string within {@code [min, max]}; {@code null} after recording the error. */
    private static String string(Map<String, Object> body, String field, int min, int max, RequestErrors.Fields errors) {
        Object value = body.get(field);
        if (value == null) {
            errors.add(field, "required");
            return null;
        }
        if (!(value instanceof String text)) {
            errors.add(field, "format");
            return null;
        }
        if (text.length() < min) {
            errors.add(field, "too_short");
            return null;
        }
        if (text.length() > max) {
            errors.add(field, "too_long");
            return null;
        }
        return text;
    }
}
