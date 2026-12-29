package app.sheasy.supporttools;

/**
 * Actor and ticket of a support request that passed {@link SupportRequestInterceptor} (request attribute
 * {@link #ATTRIBUTE}). {@code recorded} is set by {@link SupportActionLog}, so a later {@code 400} without an audit row is
 * logged as {@code support_rejected reason=body}.
 */
public final class SupportCall {

    public static final String ATTRIBUTE = "app.sheasy.supporttools.SupportCall";

    private final String actor;
    private final String ticket;
    private volatile boolean recorded;

    SupportCall(String actor, String ticket) {
        this.actor = actor;
        this.ticket = ticket;
    }

    public String actor() {
        return actor;
    }

    public String ticket() {
        return ticket;
    }

    boolean recorded() {
        return recorded;
    }

    void markRecorded() {
        recorded = true;
    }
}
