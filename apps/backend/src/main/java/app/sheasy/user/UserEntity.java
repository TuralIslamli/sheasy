package app.sheasy.user;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

/**
 * {@code users} (data-models §1). AUTH-00 maps only what the JWT filter needs; AUTH-02 adds the remaining columns.
 * Never returned from controllers.
 */
@Entity
@Table(name = "users")
public class UserEntity {

    @Id
    private UUID id;

    @Column(name = "password_changed_at", nullable = false)
    private Instant passwordChangedAt;

    protected UserEntity() {
    }

    public UUID getId() {
        return id;
    }

    public Instant getPasswordChangedAt() {
        return passwordChangedAt;
    }
}
