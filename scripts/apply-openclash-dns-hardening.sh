#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Apply OpenClash DNS leak hardening.

Required:
  --apply

Optional environment:
  ROUTER_SSH=root@192.168.31.11
  NODE_HOST=bwg-sui.example.com
  NODE_IP=203.0.113.10

This script writes OpenClash UCI settings, installs an idempotent custom overwrite
block, backs up previous config, and restarts OpenClash.
EOF
}

if [[ "${1:-}" != "--apply" ]]; then
  usage
  exit 2
fi

router_ssh="${ROUTER_SSH:-root@192.168.31.11}"
node_host="${NODE_HOST:-}"
node_ip="${NODE_IP:-}"

remote_script='
set -eu
ts=$(date +%Y%m%d-%H%M%S)
uci_backup="/tmp/openclash-dnsfix-backup-$ts.uci"
hook="/etc/openclash/custom/openclash_custom_overwrite.sh"
hook_backup="$hook.before-codex-dnsfix-$ts"

uci export openclash > "$uci_backup"
cp "$hook" "$hook_backup"

uci set openclash.config.enable_custom_dns="1"
uci set openclash.config.enable_respect_rules="1"
uci set openclash.config.append_wan_dns="0"
uci set openclash.config.append_default_dns="0"
uci set openclash.config.enable_redirect_dns="2"
uci set openclash.config.ipv6_enable="0"
uci set openclash.config.ipv6_dns="0"
uci set openclash.config.filter_aaaa_dns="1"

uci set openclash.@dns_servers[0].enabled="1"
uci set openclash.@dns_servers[0].group="default"
uci set openclash.@dns_servers[0].ip="1.1.1.1"
uci set openclash.@dns_servers[0].type="udp"
uci set openclash.@dns_servers[0].disable_ipv6="1"

uci set openclash.@dns_servers[1].enabled="1"
uci set openclash.@dns_servers[1].group="default"
uci set openclash.@dns_servers[1].ip="8.8.8.8"
uci set openclash.@dns_servers[1].type="udp"
uci set openclash.@dns_servers[1].disable_ipv6="1"

uci set openclash.@dns_servers[2].enabled="1"
uci set openclash.@dns_servers[2].group="nameserver"
uci set openclash.@dns_servers[2].ip="dns.google/dns-query"
uci set openclash.@dns_servers[2].type="https"
uci set openclash.@dns_servers[2].disable_ipv6="1"

uci set openclash.@dns_servers[4].enabled="1"
uci set openclash.@dns_servers[4].group="nameserver"
uci set openclash.@dns_servers[4].ip="dns.cloudflare.com/dns-query"
uci set openclash.@dns_servers[4].type="https"
uci set openclash.@dns_servers[4].disable_ipv6="1"

for i in 3 5 6 7 8; do
  uci set openclash.@dns_servers[$i].enabled="0" 2>/dev/null || true
  uci set openclash.@dns_servers[$i].disable_ipv6="1" 2>/dev/null || true
done

uci commit openclash

start="# Codex DNS leak fix start"
end="# Codex DNS leak fix end"
tmp_hook="/tmp/openclash_custom_overwrite.$ts.sh"
awk -v start="$start" -v end="$end" "
  \$0 == start {skip=1; next}
  \$0 == end {skip=0; next}
  !skip {print}
" "$hook" > "$tmp_hook"

block="/tmp/openclash_dnsfix_block.$ts.sh"
cat > "$block" <<BLOCK
$start
# Keep every effective DNS path away from ISP / mainland resolvers.
BLOCK

if [ -n "${NODE_HOST:-}" ] && [ -n "${NODE_IP:-}" ]; then
  printf "%s\n" "ruby_merge_hash \"\$CONFIG_FILE\" \"['\''hosts'\'']\" \"'\''$NODE_HOST'\''=>'\''$NODE_IP'\''\"" >> "$block"
fi

cat >> "$block" <<BLOCK
ruby_edit "\$CONFIG_FILE" "['\''dns'\'']['\''ipv6'\'']" "false"
ruby_edit "\$CONFIG_FILE" "['\''dns'\'']['\''respect-rules'\'']" "true"
ruby_edit "\$CONFIG_FILE" "['\''dns'\'']['\''default-nameserver'\'']" "['\''1.1.1.1#disable-ipv6=true'\'','\''8.8.8.8#disable-ipv6=true'\'']"
ruby_edit "\$CONFIG_FILE" "['\''dns'\'']['\''nameserver'\'']" "['\''https://dns.google/dns-query#disable-ipv6=true'\'','\''https://dns.cloudflare.com/dns-query#disable-ipv6=true'\'']"
ruby_edit "\$CONFIG_FILE" "['\''dns'\'']['\''fallback'\'']" "['\''https://dns.google/dns-query#disable-ipv6=true'\'','\''https://dns.cloudflare.com/dns-query#disable-ipv6=true'\'']"
ruby_edit "\$CONFIG_FILE" "['\''dns'\'']['\''nameserver-policy'\'']" "{'\''geosite:cn'\''=>['\''https://dns.google/dns-query#disable-ipv6=true'\'','\''https://dns.cloudflare.com/dns-query#disable-ipv6=true'\''], '\''geosite:geolocation-!cn'\''=>['\''https://dns.google/dns-query#disable-ipv6=true'\'','\''https://dns.cloudflare.com/dns-query#disable-ipv6=true'\'']}"
ruby_edit "\$CONFIG_FILE" "['\''dns'\'']['\''proxy-server-nameserver'\'']" "['\''https://dns.google/dns-query#disable-ipv6=true'\'','\''https://dns.cloudflare.com/dns-query#disable-ipv6=true'\'']"
$end
BLOCK

awk -v block="$block" "
  \$0 == \"exit 0\" {
    while ((getline line < block) > 0) print line
  }
  {print}
" "$tmp_hook" > "$hook"
chmod +x "$hook"

/etc/init.d/openclash restart
echo "UCI_BACKUP=$uci_backup"
echo "HOOK_BACKUP=$hook_backup"
'

NODE_HOST="$node_host" NODE_IP="$node_ip" ssh -o StrictHostKeyChecking=accept-new "$router_ssh" "NODE_HOST='$node_host' NODE_IP='$node_ip' sh -s" <<<"$remote_script"
