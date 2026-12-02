package app.sheasy.notify;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

/** No {@code FCM_CREDENTIALS} (dev, test): nothing leaves the machine. Logs the appointment id only. */
class StubPushSender implements PushSender {

    private static final Logger log = LoggerFactory.getLogger(StubPushSender.class);

    @Override
    public Result send(PushMessage message) {
        log.info("push_stub appointmentId={}", message.appointmentId());
        return new Result(Outcome.SENT, "STUB");
    }
}
