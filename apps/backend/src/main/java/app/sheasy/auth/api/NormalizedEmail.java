package app.sheasy.auth.api;

import jakarta.validation.Constraint;
import jakarta.validation.ConstraintValidator;
import jakarta.validation.ConstraintValidatorContext;
import jakarta.validation.Payload;
import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;
import java.util.regex.Pattern;

/**
 * Email after normalization (trim + lower case, done by the request record): ASCII only and the pattern of
 * specs/api.openapi.yaml {@code Email} (AUTH-01 rule 1). {@code null} is left to {@code @NotNull}.
 */
@Target({ElementType.FIELD, ElementType.METHOD, ElementType.PARAMETER, ElementType.RECORD_COMPONENT})
@Retention(RetentionPolicy.RUNTIME)
@Constraint(validatedBy = NormalizedEmail.Validator.class)
public @interface NormalizedEmail {

    String message() default "invalid email";

    Class<?>[] groups() default {};

    Class<? extends Payload>[] payload() default {};

    Pattern PATTERN = Pattern.compile("^[a-z0-9._%+-]{1,64}@[a-z0-9-]+(\\.[a-z0-9-]+)*\\.[a-z]{2,}$");

    class Validator implements ConstraintValidator<NormalizedEmail, String> {

        @Override
        public boolean isValid(String value, ConstraintValidatorContext context) {
            // The pattern is applied only to ≤ 254 chars (bounded work on hostile input); longer values fail @Size anyway.
            return value == null || value.length() <= 254 && PATTERN.matcher(value).matches();
        }
    }
}
