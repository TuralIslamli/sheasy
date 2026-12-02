package app.sheasy.clients;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.CyclicBarrier;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.TimeoutException;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.transaction.IllegalTransactionStateException;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/** CLIENT-01 rules 1–3 (find-or-create, concurrency, {@code last_activity_at}) through {@link ClientResolver}. */
class ClientResolverTest extends ClientsTestBase {

    private static final String PHONE = "+994551112233";

    @Autowired
    ClientResolver resolver;

    @Autowired
    ClientService clients;

    @Autowired
    PlatformTransactionManager transactionManager;

    TransactionTemplate tx;

    @BeforeEach
    void template() {
        tx = new TransactionTemplate(transactionManager);
    }

    UUID resolve(UUID owner, String name, String phone) {
        return tx.execute(status -> resolver.findOrCreate(owner, name, phone));
    }

    int clientCount(UUID owner) {
        return jdbc.queryForObject("SELECT count(*) FROM clients WHERE business_id = ?", Integer.class, owner);
    }

    Instant lastActivity(UUID id) {
        return jdbc.queryForObject("SELECT last_activity_at FROM clients WHERE id = ?", Timestamp.class, id).toInstant();
    }

    // ───────────── Rule 1 ─────────────

    @Test
    void samePhoneAndDifferentNamesGiveOneClientWithTheFirstName() {
        UUID first = resolve(business, "Leyla", PHONE);
        UUID second = resolve(business, "Leyla M.", PHONE);

        assertThat(second).isEqualTo(first);
        assertThat(clientCount(business)).isEqualTo(1);
        assertThat(jdbc.queryForObject("SELECT name FROM clients WHERE id = ?", String.class, first)).isEqualTo("Leyla");
    }

    @Test
    void withoutPhoneTheSameNameGivesTwoClients() {
        UUID first = resolve(business, "Leyla", null);
        UUID second = resolve(business, "Leyla", null);

        assertThat(second).isNotEqualTo(first);
        assertThat(clientCount(business)).isEqualTo(2);
    }

    @Test
    void theSamePhoneInAnotherBusinessIsAnotherClient() {
        UUID otherUser = createUser();
        UUID other = createBusiness(otherUser);

        UUID mine = resolve(business, "Leyla", PHONE);
        UUID theirs = resolve(other, "Leyla", PHONE);

        assertThat(theirs).isNotEqualTo(mine);
        assertThat(clientCount(business)).isEqualTo(1);
        assertThat(clientCount(other)).isEqualTo(1);
    }

    @Test
    void aNewClientStartsWithLastActivityNow() {
        Instant before = Instant.now().minusSeconds(1);
        UUID id = resolve(business, "Leyla", null);

        assertThat(lastActivity(id)).isBetween(before, Instant.now().plusSeconds(1));
    }

    @Test
    void callingOutsideATransactionIsAProgrammingError() {
        assertThatThrownBy(() -> resolver.findOrCreate(business, "Leyla", PHONE)).isInstanceOf(IllegalTransactionStateException.class);
        assertThatThrownBy(() -> resolver.onAppointmentCreated(business, UUID.randomUUID(), Instant.now()))
                .isInstanceOf(IllegalTransactionStateException.class);
        assertThatThrownBy(() -> resolver.onAppointmentCompleted(business, UUID.randomUUID(), Instant.now()))
                .isInstanceOf(IllegalTransactionStateException.class);
        assertThat(clientCount(business)).isZero();
    }

    // ───────────── Rule 2: concurrency ─────────────

    /** The loser's insert waits for the winner's commit; its transaction stays usable (no «current transaction is aborted»). */
    @Test
    void aCallThatLosesTheRaceLinksToTheWinnerAndItsTransactionStaysUsable() throws Exception {
        ExecutorService pool = Executors.newFixedThreadPool(2);
        CountDownLatch winnerInserted = new CountDownLatch(1);
        try {
            Future<UUID> winner = pool.submit(() -> tx.execute(status -> {
                UUID id = resolver.findOrCreate(business, "Winner", PHONE);
                winnerInserted.countDown();
                sleep(700);
                return id;
            }));
            assertThat(winnerInserted.await(10, TimeUnit.SECONDS)).isTrue();
            Future<UUID> loser = pool.submit(() -> tx.execute(status -> {
                UUID id = resolver.findOrCreate(business, "Loser", PHONE);
                appointment(business, id, "scheduled", Instant.now().plusSeconds(3600), "10");
                return id;
            }));

            assertThatThrownBy(() -> loser.get(300, TimeUnit.MILLISECONDS)).isInstanceOf(TimeoutException.class);
            UUID winnerId = winner.get(30, TimeUnit.SECONDS);
            assertThat(loser.get(30, TimeUnit.SECONDS)).isEqualTo(winnerId);
            assertThat(clientCount(business)).isEqualTo(1);
            assertThat(jdbc.queryForObject("SELECT name FROM clients WHERE id = ?", String.class, winnerId)).isEqualTo("Winner");
            assertThat(jdbc.queryForObject("SELECT count(*) FROM appointments WHERE client_id = ?", Integer.class, winnerId)).isEqualTo(1);
        } finally {
            pool.shutdownNow();
        }
    }

    @Test
    void parallelCallsWithTheSameNewPhoneGiveExactlyOneClient() throws Exception {
        int threads = 8;
        ExecutorService pool = Executors.newFixedThreadPool(threads);
        CyclicBarrier barrier = new CyclicBarrier(threads);
        try {
            List<Future<UUID>> futures = new ArrayList<>();
            for (int i = 0; i < threads; i++) {
                String name = "Caller " + (char) ('A' + i);
                futures.add(pool.submit(() -> {
                    barrier.await(10, TimeUnit.SECONDS);
                    return tx.execute(status -> {
                        UUID id = resolver.findOrCreate(business, name, PHONE);
                        appointment(business, id, "scheduled", Instant.now().plusSeconds(3600), "10");
                        return id;
                    });
                }));
            }
            List<UUID> ids = new ArrayList<>();
            for (Future<UUID> future : futures) {
                ids.add(future.get(30, TimeUnit.SECONDS));
            }

            assertThat(ids).doesNotContainNull().containsOnly(ids.get(0));
            assertThat(clientCount(business)).isEqualTo(1);
            assertThat(jdbc.queryForObject("SELECT count(*) FROM appointments WHERE business_id = ?", Integer.class, business))
                    .isEqualTo(threads);
        } finally {
            pool.shutdownNow();
        }
    }

    private static void sleep(long millis) {
        try {
            Thread.sleep(millis);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
    }

    // ───────────── Rule 3: last_activity_at ─────────────

    @Test
    void anAppointmentForAnOldClientMovesThatClientToTheTopOfTheList() {
        UUID old = client(business, "Old Client", null, ago(Duration.ofDays(30)));
        UUID recent = client(business, "Recent One", null, ago(Duration.ofDays(1)));
        assertThat(clients.list(business, null, 0, 20).items()).extracting(ClientView::id).containsExactly(recent, old);

        tx.executeWithoutResult(status -> resolver.onAppointmentCreated(business, old, Instant.now()));

        assertThat(clients.list(business, null, 0, 20).items()).extracting(ClientView::id).containsExactly(old, recent);
    }

    @Test
    void creatingAnAppointmentNeverLowersLastActivity() {
        UUID id = client(business, "Recent One", null, ago(Duration.ofDays(1)));
        Instant before = lastActivity(id);

        tx.executeWithoutResult(status -> resolver.onAppointmentCreated(business, id, ago(Duration.ofDays(100))));

        assertThat(lastActivity(id)).isEqualTo(before);
    }

    @Test
    void completingAnAppointmentRaisesLastActivityToItsStartButNeverLowersIt() {
        UUID id = client(business, "Some Client", null, ago(Duration.ofDays(10)));
        Instant start = ago(Duration.ofDays(2));

        tx.executeWithoutResult(status -> resolver.onAppointmentCompleted(business, id, start));
        assertThat(lastActivity(id)).isEqualTo(start);

        tx.executeWithoutResult(status -> resolver.onAppointmentCompleted(business, id, ago(Duration.ofDays(5))));
        assertThat(lastActivity(id)).isEqualTo(start);
    }

    @Test
    void lastActivityOfAnotherBusinessClientIsNotTouched() {
        UUID other = createBusiness(createUser());
        UUID foreign = client(other, "Foreign One", null, ago(Duration.ofDays(10)));
        Instant before = lastActivity(foreign);

        tx.executeWithoutResult(status -> resolver.onAppointmentCreated(business, foreign, Instant.now()));
        tx.executeWithoutResult(status -> resolver.onAppointmentCompleted(business, foreign, Instant.now()));

        assertThat(lastActivity(foreign)).isEqualTo(before);
    }
}
