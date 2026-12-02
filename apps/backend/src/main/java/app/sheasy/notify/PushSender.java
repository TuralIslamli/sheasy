package app.sheasy.notify;

/**
 * Sends one push (NOTIFY-02). {@link FcmPushSender} when {@code FCM_CREDENTIALS} is set, else {@link StubPushSender}
 * ({@link PushSenderConfig}). Never throws: every failure is a {@link Result}.
 */
interface PushSender {

    Result send(PushMessage message);

    enum Outcome { SENT, RETRY, INVALID_TOKEN, FAILED }

    /** @param code FCM error code or {@code HTTP_<status>} / {@code TIMEOUT}; safe to log (never a token or text) */
    record Result(Outcome outcome, String code) {
    }
}
