package app.sheasy.clients;

import java.util.List;

/** One page of a list; {@code totalItems} counts all matching rows. */
public record Paged<T>(List<T> items, int page, int size, int totalItems) {
}
