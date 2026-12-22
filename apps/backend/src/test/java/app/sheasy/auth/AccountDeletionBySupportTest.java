package app.sheasy.auth;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doNothing;
import static org.mockito.Mockito.doReturn;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.inOrder;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.spy;
import static org.mockito.Mockito.verify;

import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import java.time.Clock;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.mockito.InOrder;
import org.springframework.http.HttpStatus;

/** SUP-T4 AC T4-8: {@code deleteBySupport} = lock check → Apple token revocation → the in-app {@code delete}. */
class AccountDeletionBySupportTest {

    private final AccountDeletionService service = spy(new AccountDeletionService(null, null, null, null, null, null, null,
            null, Clock.systemUTC()));
    private final UUID user = UUID.randomUUID();
    private final Runnable audit = mock(Runnable.class);

    @Test
    void revokesAppleTokensBeforeDelete() {
        AccountDeletionService.Deletion deletion = new AccountDeletionService.Deletion(List.of(), true);
        doNothing().when(service).requireNoRecentEmailChange(user);
        doReturn(deletion).when(service).delete(user, audit);

        assertThat(service.deleteBySupport(user, audit)).isSameAs(deletion);

        InOrder order = inOrder(service);
        order.verify(service).requireNoRecentEmailChange(user);
        order.verify(service).revokeStoredAppleTokens(user);
        order.verify(service).delete(user, audit);
    }

    @Test
    void lockedAccountIsNeitherRevokedNorDeleted() {
        doThrow(new ApiException(HttpStatus.CONFLICT, ErrorCode.DELETE_LOCKED_RECENT_EMAIL_CHANGE, "locked"))
                .when(service).requireNoRecentEmailChange(user);

        assertThatThrownBy(() -> service.deleteBySupport(user, audit)).isInstanceOf(ApiException.class);

        verify(service, never()).revokeStoredAppleTokens(any());
        verify(service, never()).delete(any(), any());
    }

    @Test
    void userDeletedInParallelIsNotFound() {
        doNothing().when(service).requireNoRecentEmailChange(user);
        doThrow(new ApiException(HttpStatus.UNAUTHORIZED, ErrorCode.UNAUTHORIZED, "gone")).when(service).delete(eq(user), any());

        assertThatThrownBy(() -> service.deleteBySupport(user, audit))
                .isInstanceOfSatisfying(ApiException.class, e -> assertThat(e.code()).isEqualTo(ErrorCode.NOT_FOUND));
    }
}
