package app.sheasy.user;

import java.time.Instant;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface UserRepository extends JpaRepository<UserEntity, UUID> {

    /** Empty when the user does not exist (e.g. deleted account). */
    @Query("select u.passwordChangedAt from UserEntity u where u.id = :id")
    Optional<Instant> findPasswordChangedAtById(@Param("id") UUID id);
}
