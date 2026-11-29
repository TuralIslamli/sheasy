package app.sheasy.auth.email;

/** The provider did not accept the email. The message never contains the address, the body or provider responses. */
public class EmailSendException extends RuntimeException {

    public EmailSendException(String message) {
        super(message, null, false, false);
    }
}
