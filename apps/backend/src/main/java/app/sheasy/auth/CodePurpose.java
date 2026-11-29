package app.sheasy.auth;

/** {@code purpose} of an email code challenge ({@code otp:ch:*}, data-models §14). */
public enum CodePurpose {
    sign_in, email_change_current, email_change_new, account_deletion
}
