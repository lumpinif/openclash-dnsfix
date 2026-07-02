#!/usr/bin/env bash
set -euo pipefail

router_ssh="${ROUTER_SSH:-root@192.168.31.11}"
router_dns="${ROUTER_DNS:-192.168.31.11}"
dashboard_url="${DASHBOARD_URL:-http://192.168.31.11:9090}"
dashboard_secret="${DASHBOARD_SECRET:-}"

section() {
  printf '\n## %s\n' "$1"
}

ssh_router() {
  ssh -o StrictHostKeyChecking=accept-new "$router_ssh" "$@"
}

section "OpenClash UCI DNS Settings"
ssh_router "uci show openclash | grep -E 'openclash\\.config\\.(enable_custom_dns|enable_respect_rules|append_wan_dns|append_default_dns|enable_redirect_dns|ipv6_enable|ipv6_dns|filter_aaaa_dns|dns_port)|openclash\\.@dns_servers\\[[0-9]+\\]\\.(enabled|group|ip|type|disable_ipv6)' || true"

section "Generated Runtime DNS Blocks"
ssh_router "for f in /etc/openclash/*.yaml /tmp/etc/openclash/*.yaml; do [ -f \"\$f\" ] || continue; echo \"### \$f\"; sed -n '/^hosts:/,/^dns:/p; /^dns:/,/^proxies:/p' \"\$f\" | sed -n '1,160p'; done"

section "Mainland Resolver Hits In Runtime DNS"
ssh_router "for f in /etc/openclash/*.yaml /tmp/etc/openclash/*.yaml; do [ -f \"\$f\" ] || continue; sed -n '/^dns:/,/^proxies:/p' \"\$f\" | grep -nE '114\\.114\\.114\\.114|119\\.29\\.29\\.29|223\\.5\\.5\\.5|doh\\.pub|dns\\.alidns|120\\.' && echo \"### \$f\"; done || true"

section "Router DNS Query"
for domain in browserleaks.com dnsleaktest.com google.com apple.com openai.com; do
  printf '%s A: ' "$domain"
  dig +tries=1 +time=3 +short @"$router_dns" "$domain" A | tr '\n' ' '
  printf '\n%s AAAA: ' "$domain"
  dig +tries=1 +time=3 +short @"$router_dns" "$domain" AAAA | tr '\n' ' '
  printf '\n'
done

if [[ -n "$dashboard_secret" ]]; then
  section "Mihomo DNS Connections"
  curl -sS --max-time 5 -H "Authorization: Bearer $dashboard_secret" "$dashboard_url/connections" |
    jq '[.connections[] | select((.metadata.host // "" | test("dns|google|cloudflare|alidns|doh|114|119|223")) or (.metadata.destinationIP // "" | test("114\\.|119\\.|120\\.|183\\.|223\\."))) | {host:.metadata.host, dst:.metadata.destinationIP, port:.metadata.destinationPort, chain:.chains, rule:.rule, rulePayload:.rulePayload}] | .[0:80]'
fi
