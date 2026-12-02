package app.sheasy.profile.api;

import io.swagger.v3.oas.annotations.media.Schema;

/**
 * {@code ChangeSlugRequest}. Read as a raw JSON value so that a missing, {@code null} or non-string {@code slug} is
 * {@code 400 VALIDATION_ERROR} (Jackson would coerce {@code 123} to {@code "123"}). The format is checked after
 * lower-casing by the service ({@code SLUG_INVALID}), so {@code Aynur-Nails} is accepted.
 */
public class ChangeSlugRequest {

    private Object slug;

    @Schema(type = "string", requiredMode = Schema.RequiredMode.REQUIRED, minLength = 3, maxLength = 30,
            pattern = "^[a-z0-9](?:[a-z0-9]|-(?!-)){1,28}[a-z0-9]$")
    public Object getSlug() {
        return slug;
    }

    public void setSlug(Object slug) {
        this.slug = slug;
    }

    String requireSlug() {
        if (slug instanceof String text) {
            return text;
        }
        RequestErrors.Fields fields = new RequestErrors.Fields();
        fields.add("slug", slug == null ? "required" : "format");
        throw fields.toException();
    }
}
