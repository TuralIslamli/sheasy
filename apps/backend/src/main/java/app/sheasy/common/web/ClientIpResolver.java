package app.sheasy.common.web;

import app.sheasy.config.SheasyProperties;
import jakarta.servlet.http.HttpServletRequest;
import java.net.Inet4Address;
import java.net.InetAddress;
import java.net.UnknownHostException;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.List;
import java.util.regex.Pattern;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.security.web.util.matcher.IpAddressMatcher;
import org.springframework.stereotype.Component;

/**
 * Client IP behind trusted proxies (AUTH-00 rule 8, D-48, release-1 §8 rule 7).
 * <ul>
 *   <li>{@code hops = 0}: the socket address.</li>
 *   <li>{@code hops = N}: the {@code X-Forwarded-For} entry at index (entries − N); fewer entries than N → socket address.
 *       Entries left of it are client-controlled and ignored.</li>
 *   <li>Cloudflare mode: {@code CF-Connecting-IP} is used only when the hop resolved above (the address that connected
 *       to our edge) is inside {@code CLOUDFLARE_IP_RANGES}; otherwise the header is ignored.</li>
 * </ul>
 * Header values are accepted only as IP literals (never resolved via DNS); anything else falls back to the socket address.
 */
@Component
public class ClientIpResolver {

    private static final Pattern IPV4 = Pattern.compile(
            "^((25[0-5]|2[0-4]\\d|1\\d\\d|[1-9]?\\d)\\.){3}(25[0-5]|2[0-4]\\d|1\\d\\d|[1-9]?\\d)$");
    private static final Pattern IPV6_CHARS = Pattern.compile("^[0-9a-fA-F:.]+$");

    private final int hops;
    private final boolean cloudflare;
    private final List<IpAddressMatcher> cloudflareRanges;

    @Autowired
    public ClientIpResolver(SheasyProperties properties) {
        this(properties.trustedProxy().hops(), properties.trustedProxy().cloudflare(),
                properties.trustedProxy().cloudflareIpRanges());
    }

    public ClientIpResolver(int hops, boolean cloudflare, List<String> cloudflareIpRanges) {
        if (hops < 0) {
            throw new IllegalStateException("TRUSTED_PROXY_HOPS must be >= 0");
        }
        if (cloudflare && cloudflareIpRanges.isEmpty()) {
            throw new IllegalStateException("CLOUDFLARE_IP_RANGES is required when TRUSTED_PROXY_CLOUDFLARE=true");
        }
        this.hops = hops;
        this.cloudflare = cloudflare;
        this.cloudflareRanges = cloudflareIpRanges.stream().map(String::trim).filter(s -> !s.isEmpty())
                .map(IpAddressMatcher::new).toList();
    }

    public String resolve(HttpServletRequest request) {
        String hopAddress = fromForwardedFor(request);
        if (cloudflare) {
            String connecting = request.getHeader("CF-Connecting-IP");
            if (connecting != null && isIpLiteral(connecting.trim()) && isCloudflare(hopAddress)) {
                return connecting.trim();
            }
        }
        return hopAddress;
    }

    private String fromForwardedFor(HttpServletRequest request) {
        String socketAddress = request.getRemoteAddr();
        if (hops == 0) {
            return socketAddress;
        }
        List<String> entries = new ArrayList<>();
        for (String header : Collections.list(request.getHeaders("X-Forwarded-For"))) {
            for (String entry : header.split(",")) {
                if (!entry.isBlank()) {
                    entries.add(entry.trim());
                }
            }
        }
        if (entries.size() < hops) {
            return socketAddress;
        }
        String candidate = entries.get(entries.size() - hops);
        return isIpLiteral(candidate) ? candidate : socketAddress;
    }

    private boolean isCloudflare(String address) {
        return isIpLiteral(address) && cloudflareRanges.stream().anyMatch(range -> range.matches(address));
    }

    /**
     * Key of IP-based rate limits (TECH-02, Leyla BOOKING-01 F-2): IPv4 as is, IPv4-mapped IPv6 as its IPv4, other IPv6
     * as the canonical /64 prefix (a subscriber usually owns a whole /64). Anything else is returned unchanged.
     */
    public static String limitKey(String ip) {
        if (ip == null || ip.indexOf(':') < 0 || !isIpLiteral(ip)) {
            return ip;
        }
        try {
            InetAddress address = InetAddress.getByName(ip);
            if (address instanceof Inet4Address) {
                return address.getHostAddress();
            }
            byte[] bytes = address.getAddress();
            Arrays.fill(bytes, 8, 16, (byte) 0);
            return InetAddress.getByAddress(bytes).getHostAddress() + "/64";
        } catch (UnknownHostException e) {
            return ip;
        }
    }

    static boolean isIpLiteral(String value) {
        if (value == null || value.isEmpty()) {
            return false;
        }
        if (IPV4.matcher(value).matches()) {
            return true;
        }
        if (value.indexOf(':') < 0 || !IPV6_CHARS.matcher(value).matches()) {
            return false;
        }
        try {
            // A string containing ':' is parsed as an IPv6 literal: no DNS lookup.
            InetAddress.getByName(value);
            return true;
        } catch (UnknownHostException e) {
            return false;
        }
    }
}
