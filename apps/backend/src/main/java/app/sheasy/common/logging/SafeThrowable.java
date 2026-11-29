package app.sheasy.common.logging;

import java.util.IdentityHashMap;
import java.util.Map;

/**
 * Describes a throwable for logs <b>without its messages</b>: exception messages may carry PII
 * (e.g. PostgreSQL constraint errors include the whole failing row, Jackson parse errors include body fragments).
 * Output: class names of the cause chain and their top stack frames.
 */
public final class SafeThrowable {

    private static final int MAX_FRAMES = 15;
    private static final int MAX_CAUSES = 5;

    private SafeThrowable() {
    }

    public static String describe(Throwable throwable) {
        StringBuilder out = new StringBuilder();
        Map<Throwable, Boolean> seen = new IdentityHashMap<>();
        Throwable current = throwable;
        int depth = 0;
        while (current != null && depth < MAX_CAUSES && seen.put(current, Boolean.TRUE) == null) {
            if (depth > 0) {
                out.append("\nCaused by: ");
            }
            out.append(current.getClass().getName());
            StackTraceElement[] frames = current.getStackTrace();
            for (int i = 0; i < Math.min(frames.length, MAX_FRAMES); i++) {
                out.append("\n\tat ").append(frames[i]);
            }
            current = current.getCause();
            depth++;
        }
        return out.toString();
    }
}
