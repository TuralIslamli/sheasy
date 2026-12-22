package app.sheasy.supporttools;

import org.apache.catalina.connector.Connector;
import org.springframework.boot.tomcat.servlet.TomcatServletWebServerFactory;
import org.springframework.boot.web.server.WebServerFactoryCustomizer;
import org.springframework.stereotype.Component;

/**
 * Second Tomcat connector for the support tools (specs/support-tools.md §2.4 rule 1). The address {@code 127.0.0.1} is
 * set on the connector itself, so {@code server.address} never widens it. Not published by the Dockerfile or Render.
 */
@Component
public class SupportPort implements WebServerFactoryCustomizer<TomcatServletWebServerFactory> {

    static final String LOOPBACK = "127.0.0.1";

    private final SupportProperties properties;
    private volatile Connector connector;

    public SupportPort(SupportProperties properties) {
        this.properties = properties;
    }

    @Override
    public void customize(TomcatServletWebServerFactory factory) {
        if (!properties.enabled()) {
            return;
        }
        Connector support = new Connector();
        support.setPort(properties.port());
        support.setProperty("address", LOOPBACK);
        factory.addAdditionalConnectors(support);
        connector = support;
    }

    /** The bound port, or {@code -1} when the support port is off or not started. */
    public int localPort() {
        Connector current = connector;
        return current == null ? -1 : current.getLocalPort();
    }

    /** {@code true} when a request with this {@code getLocalPort()} arrived on the support connector. */
    public boolean matches(int requestLocalPort) {
        int port = localPort();
        return port > 0 && port == requestLocalPort;
    }

    Connector connector() {
        return connector;
    }
}
