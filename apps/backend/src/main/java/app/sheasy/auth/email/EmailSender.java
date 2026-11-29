package app.sheasy.auth.email;

/**
 * Sends transactional emails (release-1 §6.2 rule 10). One implementation is active, selected by {@code EMAIL_PROVIDER}
 * ({@link EmailSenderConfig}). At most 5 s per call, no retry.
 */
public interface EmailSender {

    /** @throws EmailSendException when the provider did not accept the email (error or timeout) */
    void send(EmailMessage message);
}
