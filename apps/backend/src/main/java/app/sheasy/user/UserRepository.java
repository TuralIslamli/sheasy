package app.sheasy.user;

import java.time.Instant;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface UserRepository extends JpaRepository<UserEntity, UUID> {

    /**
     * {@code users.tokens_valid_after} (data-models §1): access tokens issued earlier are rejected.
     * Empty when the user does not exist (e.g. deleted account).
     */
    @Query("select u.tokensValidAfter from UserEntity u where u.id = :id")
    Optional<Instant> findTokensValidAfterById(@Param("id") UUID id);
}
