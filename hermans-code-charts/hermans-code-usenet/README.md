# hermans-code-usenet

NZBGet + Sonarr in a single pod, with all egress routed through Proton VPN via
a gluetun native sidecar that owns the shared network namespace. Intended for
public-domain media (early-1900s film/TV); Usenet is preferred over torrents
for older content because it does not depend on seeders staying online.

## Storage

All four PVCs use the `media-storage` Longhorn class (single replica, defined in
Andromeda `core-charts/longhorn-extras`) and are **excluded from recurring
backups**: they carry `recurring-job.longhorn.io/source: enabled` plus a
`recurring-job-group.longhorn.io/no-backup: enabled` label. Longhorn only
auto-adds volumes with *no* recurring-job labels to the `default` group, and no
RecurringJob exists for `no-backup`, so nothing runs against these volumes. To
opt one back in (e.g. Sonarr config), remove both labels from its PVC.

The media volume is mounted at `/downloads` in both NZBGet and Sonarr:
NZBGet's default `DestDir=/downloads` works unmodified, paths match exactly so
Sonarr needs no remote path mapping, and imports hardlink within one filesystem.
Add `/downloads/tv` as the Sonarr root folder; raw downloads land in the volume
root and are imported (hardlinked) into the library tree.

## Before first sync

Seal the Proton VPN WireGuard private key into `templates/sealed-secret.yaml`
(see the comment there for the exact `kubeseal` commands). Until then the
deployment stays in `CreateContainerConfigError` — safe, but nothing downloads.

## Post-deploy setup (one-time, in web UIs)

1. **NZBGet** (`https://nzbget.internal.hermans-code.com`): add your Usenet
   provider(s) under *Settings → News servers* (a paid provider with good
   retention is required; NZBGet ships without one), then change the default
   credentials (*Settings → Security*, default user `nzbget`). Optionally add a
   category named `sonarr` so Sonarr jobs are grouped.
2. **Sonarr** (`https://sonarr.internal.hermans-code.com`): *Settings → Download
   Clients → NZBGet*: host `localhost`, port `6789`, the credentials from step 1,
   category `sonarr`. Add `/downloads/tv` as root folder.

## Ingress / DNS

Served on the Traefik `internal` entrypoint only (never public), per
Andromeda `docs/exposing-private-services.md`. The `*.internal.hermans-code.com`
wildcard already resolves to the internal VIP; open items from that guide apply:
verify the NetBird nameserver push for this domain and confirm the first
Certificate under `hermans-code.com` completes DNS-01 via `letsencrypt-dns`.

Verify from a home client:

```sh
dig +short sonarr.internal.hermans-code.com   # expect 192.168.253.2
curl -sk https://sonarr.internal.hermans-code.com/ping
```

## Notes

- Port forwarding is intentionally off — Usenet needs no inbound connections.
- `DNS_KEEP_NAMESERVER=on` keeps app DNS on cluster CoreDNS so in-cluster service
  discovery and internal-only names stay resolvable; domain lookups then leave via
  node egress instead of the tunnel — a deliberate tradeoff (gluetun logs a warning
  for it).
- `HEALTH_RESTART_VPN=off` disables gluetun's internal healthcheck (known false
  positives under NAT, qdm12/gluetun#2942); external startup/liveness probes on
  `tun0` gate and recover the sidecar instead.
- App containers run as UID/GID 1000 (`PUID`/`PGID`); a one-shot initContainer
  fixes ownership of fresh media volumes, which mount root-owned otherwise.