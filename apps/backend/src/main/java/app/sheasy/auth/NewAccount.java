package app.sheasy.auth;

/** Input of account creation (release-1 §6.18 rule 2). {@code method} ∈ {email, google, apple}. */
public record NewAccount(String email, AppLocale locale, String termsVersion, String privacyPolicyVersion, String method) {

    @Override
    public String toString() {
        return "NewAccount[method=" + method + "]";
    }
}
