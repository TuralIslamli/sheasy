package app.sheasy.business;

import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.security.AuthenticatedUser;
import java.util.List;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;
import org.springframework.web.context.annotation.RequestScope;

/**
 * The caller's business for the current request (release-1 §6.18 rule 4, D-59). R1 invariant: every user has exactly one
 * membership, role {@code owner}. A caller without a membership is treated like a deleted user: {@code 401 UNAUTHORIZED}.
 * Repositories and services for business data take the {@code businessId} from here, never a {@code userId}.
 * A future salon level replaces the single-membership lookup with a business selector and role checks.
 */
@Component
@RequestScope
public class BusinessContext {

    private final JdbcTemplate jdbc;
    private Membership membership;

    public BusinessContext(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public UUID currentBusinessId() {
        return membership().businessId();
    }

    public BusinessRole currentRole() {
        return membership().role();
    }

    private Membership membership() {
        if (membership == null) {
            membership = load(currentUserId());
        }
        return membership;
    }

    private Membership load(UUID userId) {
        List<Membership> memberships = jdbc.query(
                "SELECT business_id, role FROM business_members WHERE user_id = ?",
                (rs, row) -> new Membership(rs.getObject("business_id", UUID.class), BusinessRole.valueOf(rs.getString("role"))),
                userId);
        if (memberships.isEmpty()) {
            throw unauthorized();
        }
        if (memberships.size() > 1) {
            // Violates the R1 invariant (release-1 §6.18 rule 3): a data error, not a client error.
            throw new IllegalStateException("User has more than one business membership");
        }
        return memberships.get(0);
    }

    private static UUID currentUserId() {
        Authentication authentication = SecurityContextHolder.getContext().getAuthentication();
        if (authentication != null && authentication.getPrincipal() instanceof AuthenticatedUser user) {
            return user.userId();
        }
        throw unauthorized();
    }

    private static ApiException unauthorized() {
        return new ApiException(HttpStatus.UNAUTHORIZED, ErrorCode.UNAUTHORIZED, "Authentication required");
    }

    private record Membership(UUID businessId, BusinessRole role) {
    }
}
