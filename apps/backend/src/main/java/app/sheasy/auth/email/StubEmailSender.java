package app.sheasy.auth.email;

import app.sheasy.common.logging.PiiMasker;
import java.util.ArrayDeque;
import java.util.Deque;
import java.util.List;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

/**
 * {@code EMAIL_PROVIDER=stub} (dev, test, stg with synthetic data; forbidden in prod, D-66): keeps the last messages in
 * memory for tests and logs only the tag and the masked address. Never logs or returns a code through any endpoint
 * (docs/SECURITY.md, «Email provider stub»).
 */
public class StubEmailSender implements EmailSender {

    private static final Logger log = LoggerFactory.getLogger(StubEmailSender.class);
    private static final int KEPT = 100;

    private final Deque<EmailMessage> messages = new ArrayDeque<>();
    private volatile boolean failing;

    @Override
    public void send(EmailMessage message) {
        if (failing) {
            throw new EmailSendException("Stub email sender is configured to fail");
        }
        synchronized (messages) {
            if (messages.size() == KEPT) {
                messages.removeFirst();
            }
            messages.addLast(message);
        }
        log.info("Stub email {} to {}", message.tag(), PiiMasker.maskEmail(message.to()));
    }

    /** Messages kept in memory, oldest first (tests only). */
    public List<EmailMessage> messages() {
        synchronized (messages) {
            return List.copyOf(messages);
        }
    }

    public List<EmailMessage> messagesTo(String address) {
        return messages().stream().filter(message -> message.to().equals(address)).toList();
    }

    public void clear() {
        synchronized (messages) {
            messages.clear();
        }
    }

    /** Makes every following {@link #send} fail like a provider error (tests only). */
    public void setFailing(boolean failing) {
        this.failing = failing;
    }
}
