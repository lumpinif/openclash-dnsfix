# DNS Leak Playbook

## Topology Model

Keep three layers separate:

- DHCP truth: iKuai decides client IP, gateway, and DNS.
- Gateway truth: the client must use iStoreOS as router/DNS if it should use OpenClash.
- OpenClash truth: generated runtime YAML controls actual Mihomo DNS behavior.

Example target state:

- iKuai: `192.168.31.1`
- iStoreOS/OpenClash: `192.168.31.11`
- iPhone static DHCP: gateway `192.168.31.11`, DNS `192.168.31.11`, DNS2 empty
- OpenClash DNS listen: `0.0.0.0:7874`
- OpenClash enhanced mode: `fake-ip`

## Evidence Matrix

| Evidence | Meaning | Common fix |
| --- | --- | --- |
| iPhone Wi-Fi page shows router `192.168.31.1` | Client bypasses OpenClash | Fix iKuai static DHCP for current private Wi-Fi MAC |
| BrowserLeaks exit IP is VPS but DNS includes ISP/mainland | Traffic is proxied but DNS leaks | Fix OpenClash DNS hijack/upstreams/IPv6 |
| `dig @iStoreOS domain A` returns `198.18.0.x` | OpenClash fake-ip DNS is responding | Look for bypass path instead of DNS service outage |
| Runtime YAML still has `114.114.114.114`, `119.29.29.29`, `223.5.5.5`, `doh.pub`, or `dns.alidns.com` | Effective DNS still includes mainland resolvers | Override runtime DNS, not only UI source config |
| `proxy-server-nameserver` uses DoH hostnames and logs show node DNS failure | Bootstrap DNS loop | Use static host mapping for node domain or a deliberate bootstrap resolver |
| AAAA answers leak or IPv6 test succeeds outside proxy | IPv6 path bypasses OpenClash | Disable IPv6 DNS/proxy unless explicitly supported |

## Read-Only Audit

Use the audit script from this skill folder:

```bash
ROUTER_SSH=root@192.168.31.11 \
DASHBOARD_SECRET=optional-secret \
./scripts/audit-openclash-dns.sh
```

Minimum manual checks:

```bash
ssh root@192.168.31.11 'uci show openclash | grep -i dns'
ssh root@192.168.31.11 'sed -n "/^hosts:/,/^dns:/p; /^dns:/,/^proxies:/p" /etc/openclash/*.yaml'
dig +tries=1 +time=3 @192.168.31.11 browserleaks.com A
dig +tries=1 +time=3 @192.168.31.11 browserleaks.com AAAA
```

If using the Mihomo API, pass the secret in an HTTP header and never print full configs:

```bash
curl -H "Authorization: Bearer $DASHBOARD_SECRET" \
  http://192.168.31.11:9090/connections
```

Summarize only DNS upstream hosts, destination IPs, chains, rules, and health.

## Fix Pattern

Apply these only after the user approves router changes.

Core OpenClash settings:

- `enable_redirect_dns=2` for Firewall Redirect.
- `enable_custom_dns=1`.
- `enable_respect_rules=1`.
- `append_wan_dns=0`.
- `append_default_dns=0`.
- `ipv6_enable=0`.
- `ipv6_dns=0`.
- `filter_aaaa_dns=1`.

Effective runtime YAML should look like this shape:

```yaml
dns:
  enable: true
  ipv6: false
  listen: 0.0.0.0:7874
  default-nameserver:
    - 1.1.1.1#disable-ipv6=true
    - 8.8.8.8#disable-ipv6=true
  nameserver:
    - https://dns.google/dns-query#disable-ipv6=true
    - https://dns.cloudflare.com/dns-query#disable-ipv6=true
  nameserver-policy:
    geosite:cn:
      - https://dns.google/dns-query#disable-ipv6=true
      - https://dns.cloudflare.com/dns-query#disable-ipv6=true
    geosite:geolocation-!cn:
      - https://dns.google/dns-query#disable-ipv6=true
      - https://dns.cloudflare.com/dns-query#disable-ipv6=true
  proxy-server-nameserver:
    - https://dns.google/dns-query#disable-ipv6=true
    - https://dns.cloudflare.com/dns-query#disable-ipv6=true
  fallback:
    - https://dns.google/dns-query#disable-ipv6=true
    - https://dns.cloudflare.com/dns-query#disable-ipv6=true
  enhanced-mode: fake-ip
  respect-rules: true
```

If `proxy-server-nameserver` creates a bootstrap loop, add a static host mapping for the node domain:

```yaml
hosts:
  example-node.example.com: 203.0.113.10
```

Only use static hosts after verifying the node IP from a trusted current source. Warn that it can become stale if the node provider changes IP.

## Validation

Router-side validation:

```bash
dig +tries=1 +time=3 +short @192.168.31.11 browserleaks.com A
dig +tries=1 +time=3 +short @192.168.31.11 browserleaks.com AAAA
ssh root@192.168.31.11 'sed -n "/^dns:/,/^proxies:/p" /etc/openclash/v1_mk.yaml'
```

Expected:

- A queries return `198.18.0.x`.
- AAAA queries are empty when IPv6 is intentionally disabled.
- Runtime DNS section contains no ISP/mainland resolvers.
- OpenClash connections show DNS upstreams routed through a working proxy chain.

User-device validation:

- Toggle Wi-Fi off/on on the affected phone.
- Confirm Wi-Fi details: router and DNS are iStoreOS.
- Reopen BrowserLeaks/IPLeak in a fresh tab.
- DNS result should not include ISP/mainland resolvers.

## Rollback

Always capture both:

```bash
ssh root@192.168.31.11 'uci export openclash > /tmp/openclash-before-dnsfix.uci'
ssh root@192.168.31.11 'cp /etc/openclash/custom/openclash_custom_overwrite.sh /etc/openclash/custom/openclash_custom_overwrite.sh.before-dnsfix'
```

Rollback commands:

```bash
ssh root@192.168.31.11 'uci import openclash < /tmp/openclash-before-dnsfix.uci && uci commit openclash'
ssh root@192.168.31.11 'cp /etc/openclash/custom/openclash_custom_overwrite.sh.before-dnsfix /etc/openclash/custom/openclash_custom_overwrite.sh'
ssh root@192.168.31.11 '/etc/init.d/openclash restart'
```

## Reporting

Report in this order:

1. Current topology truth.
2. Confirmed leak evidence.
3. Root cause classification.
4. Exact changes made.
5. Router-side validation.
6. Remaining device-side test for the user.
