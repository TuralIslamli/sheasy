package app.sheasy.auth;

import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

/** {@code POST /v1/auth/email/verify} after the code check (AUTH-01 rules 11–13). */
@Service
public class EmailSignInService {

    static final String METHOD = "email";

    private final EmailCodeService codes;
    private final AccountService accounts;
    private final SessionService sessions;
    private final AuthProperties properties;

    public EmailSignInService(EmailCodeService codes, AccountService accounts, SessionService sessions,
                              AuthProperties properties) {
        this.codes = codes;
        this.accounts = accounts;
        this.sessions = sessions;
        this.properties = properties;
    }

    public Result verify(UUID challengeId, String code, AppLocale locale, String acceptedTermsVersion,
                         String acceptedPrivacyPolicyVersion, String clientIp) {
        EmailCodeService.VerifiedChallenge challenge = codes.verify(challengeId, code, CodePurpose.sign_in, null, clientIp);
        String email = challenge.email();
        if (email == null) {
            // Cannot happen for sign_in challenges created by this service; treated like an unusable challenge.
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.OTP_EXPIRED, "Code expired or unknown");
        }
        Optional<UUID> existing = accounts.signInExisting(email, METHOD);
        AccountService.SignInResult result;
        if (existing.isPresent()) {
            result = new AccountService.SignInResult(existing.get(), false);
        } else {
            AuthProperties.Legal legal = properties.legal();
            if (!legal.termsVersion().equals(acceptedTermsVersion)
                    || !legal.privacyPolicyVersion().equals(acceptedPrivacyPolicyVersion)) {
                codes.restore(challenge);
                Map<String, Object> details = new LinkedHashMap<>();
                details.put("termsVersion", legal.termsVersion());
                details.put("privacyPolicyVersion", legal.privacyPolicyVersion());
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.LEGAL_VERSION_MISMATCH,
                        "Accepted legal versions are not current", details);
            }
            result = accounts.createOrSignIn(new NewAccount(email, locale, legal.termsVersion(),
                    legal.privacyPolicyVersion(), METHOD));
        }
        return new Result(sessions.issue(result.userId()), result.isNewUser());
    }

    public record Result(SessionService.Tokens tokens, boolean isNewUser) {
    }
}
