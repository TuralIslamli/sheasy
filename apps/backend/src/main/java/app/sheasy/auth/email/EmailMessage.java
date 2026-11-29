package app.sheasy.auth.email;

/** One transactional email (release-1 §6.2 rule 10). {@code toString} never prints the address or the bodies. */
public record EmailMessage(String to, String subject, String textBody, String htmlBody, String tag) {

    @Override
    public String toString() {
        return "EmailMessage[tag=" + tag + "]";
    }
}
