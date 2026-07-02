# openclash-dnsfix

`openclash-dnsfix` is an agent skill for diagnosing and fixing DNS leaks in home networks that use OpenClash.

It is built for setups like this:

- iKuai as the main router and DHCP authority.
- iStoreOS as a bypass gateway.
- OpenClash/Mihomo in fake-ip mode.
- Client devices such as iPhone routed through iStoreOS by static DHCP.

The skill is intentionally credential-free. It does not include router passwords, dashboard secrets, subscription URLs, node UUIDs, proxy passwords, or private keys.

## When To Use It

Use this skill when:

- BrowserLeaks or IPLeak shows DNS servers from your ISP or mainland China while your public IP is your proxy/VPS.
- iPhone, iPad, Apple TV, or another LAN client should route through OpenClash but cannot access Google or foreign sites.
- OpenClash is in fake-ip mode and DNS behavior is confusing.
- iKuai static DHCP, iStoreOS gateway, and OpenClash DNS hijacking need to be checked together.

## Install With npx skills

You need Node.js installed so `npx` is available.

For the simplest global install, run:

```bash
npx --yes skills add lumpinif/openclash-dnsfix -g
```

The installer may ask which agent to install into. Choose your agent, for example Codex.

If you want a non-interactive Codex-only install, use:

```bash
npx --yes skills add lumpinif/openclash-dnsfix -g --agent codex --skill openclash-dnsfix -y
```

Then start a new agent session so the skill list refreshes.

## Verify Install

List global skills:

```bash
npx --yes skills list -g
```

You should see:

```text
openclash-dnsfix
```

## How To Use It

Ask your agent something like:

```text
Use openclash-dnsfix to audit my iKuai + iStoreOS + OpenClash DNS leak.
Do not change router settings until I approve.
```

The skill starts read-only. It checks:

- Whether the client device is really using iStoreOS as gateway and DNS.
- Whether OpenClash returns fake-ip answers such as `198.18.0.x`.
- Whether the generated OpenClash runtime YAML still contains ISP/mainland DNS servers.
- Whether DNS hijacking is using Firewall Redirect.
- Whether IPv6 DNS is bypassing OpenClash.

## Included Files

- `SKILL.md`: concise skill entrypoint.
- `references/playbook.md`: full diagnosis, fix, validation, and rollback guide.
- `scripts/audit-openclash-dns.sh`: read-only audit helper.
- `scripts/apply-openclash-dns-hardening.sh`: explicit apply helper with backups and OpenClash restart.

## Update

```bash
npx --yes skills update openclash-dnsfix -g
```

## Remove

```bash
npx --yes skills remove openclash-dnsfix -g
```

## Safety Notes

- Do not paste router passwords or proxy secrets into public issues.
- Do not publish raw OpenClash configs unless secrets are removed.
- Always capture a UCI backup before applying router changes.
