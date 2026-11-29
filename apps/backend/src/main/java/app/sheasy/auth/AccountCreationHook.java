package app.sheasy.auth;

/**
 * Test seam (AUTH-01 AC «parallel sign-up»): called after the existing-user lookup and before the account insert.
 * Production code defines no implementation.
 */
public interface AccountCreationHook {

    void beforeCreate(String email);
}
