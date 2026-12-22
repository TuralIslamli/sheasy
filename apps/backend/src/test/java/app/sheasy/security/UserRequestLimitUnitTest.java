package app.sheasy.security;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;

import app.sheasy.common.error.ErrorCode;
import app.sheasy.common.ratelimit.RateLimitExceededException;
import app.sheasy.common.ratelimit.RateLimiter;
import io.micrometer.core.instrument.MeterRegistry;
import java.time.Duration;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.support.StaticListableBeanFactory;
import org.springframework.data.redis.RedisConnectionFailureException;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.security.authentication.AnonymousAuthenticationToken;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.authority.AuthorityUtils;
import org.springframework.security.core.context.SecurityContextHolder;

/** TECH-09 interceptor without Redis: who is counted, with which key and limit. */
class UserRequestLimitUnitTest {

    private final RateLimiter rateLimiter = mock(RateLimiter.class);
    private final UserRequestLimit limit = new UserRequestLimit(rateLimiter,
            new StaticListableBeanFactory().getBeanProvider(MeterRegistry.class));

    @AfterEach
    void clear() {
        SecurityContextHolder.clearContext();
    }

    private boolean handle() {
        return limit.preHandle(new MockHttpServletRequest(), new MockHttpServletResponse(), new Object());
    }

    @Test
    void authenticatedUserIsCountedInOwnBucket() {
        UUID user = UUID.randomUUID();
        SecurityContextHolder.getContext().setAuthentication(
                UsernamePasswordAuthenticationToken.authenticated(new AuthenticatedUser(user), null, List.of()));
        assertThat(handle()).isTrue();
        verify(rateLimiter).enforce("rl:api:" + user, 300, Duration.ofMinutes(1));
    }

    @Test
    void anonymousRequestsAreNotCounted() {
        assertThat(handle()).isTrue();
        SecurityContextHolder.getContext().setAuthentication(
                new AnonymousAuthenticationToken("k", "anonymousUser", AuthorityUtils.createAuthorityList("ROLE_ANONYMOUS")));
        assertThat(handle()).isTrue();
        verify(rateLimiter, never()).enforce(anyString(), anyInt(), any(Duration.class));
    }

    @Test
    void limitExceededPropagatesAs429() {
        SecurityContextHolder.getContext().setAuthentication(
                UsernamePasswordAuthenticationToken.authenticated(new AuthenticatedUser(UUID.randomUUID()), null, List.of()));
        doThrow(new RateLimitExceededException(ErrorCode.RATE_LIMITED, 30)).when(rateLimiter)
                .enforce(anyString(), anyInt(), any(Duration.class));
        assertThatThrownBy(this::handle).isInstanceOf(RateLimitExceededException.class);
    }

    @Test
    void redisFailureLetsTheRequestThroughAndIsCounted() {
        SecurityContextHolder.getContext().setAuthentication(
                UsernamePasswordAuthenticationToken.authenticated(new AuthenticatedUser(UUID.randomUUID()), null, List.of()));
        doThrow(new RedisConnectionFailureException("x")).when(rateLimiter).enforce(anyString(), anyInt(), any(Duration.class));
        assertThat(handle()).isTrue();
        assertThat(limit.registry().counter(UserRequestLimit.FAIL_OPEN).count()).isEqualTo(1.0);
    }
}
