package app.sheasy.user;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

/**
 * {@code users} (data-models §1). Maps only what the JWT filter needs; the auth tasks (AUTH-01…03) add the remaining columns.
 * Never returned from controllers.
 */
@Entity
@Table(name = "users")
public class UserEntity {

    @Id
    private UUID id;

    @Column(name = "tokens_valid_after", nullable = false)
    private Instant tokensValidAfter;

    protected UserEntity() {
    }

    public UUID getId() {
        return id;
    }

    public Instant getTokensValidAfter() {
        return tokensValidAfter;
    }
}
