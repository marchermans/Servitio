# hermans-code-usenet

Media stack for public-domain content (early-1900s film/TV). Two pods:

- **usenet pod** — NZBGet (downloader), Sonarr (TV), Radarr (movies), Prowlarr
  (indexer manager) and Seerr (requests/discovery UI) in one pod; all egress
  routed through Proton VPN via a gluetun native sidecar that owns the shared
  network namespace. Usenet is preferred over torrents for older content
  because it does not depend on seeders staying online.
- **jellyfin pod** — media server at `media.internal.hermans-code.com`, its own
  Deployment reading the shared RWX media volume read-only. No VPN sidecar: it
  only serves internal clients, so it stays decoupled from the download stack's
  lifecycle and network namespace.

## Storage

All eight PVCs use the `media-storage` Longhorn class (single replica, defined in
Andromeda `core-charts/longhorn-extras`) and are **excluded from recurring
backups**: they carry `recurring-job.longhorn.io/source: enabled` plus a
`recurring-job-group.longhorn.io/no-backup: enabled` label. Longhorn only
auto-adds volumes with *no* recurring-job labels to the `default` group, and no
RecurringJob exists for `no-backup`, so nothing runs against these volumes. To
opt one back in (e.g. Sonarr config), remove both labels from its PVC.

The **media volume is RWX** (`ReadWriteMany`) — the only shared volume: the
usenet pod writes to it, the Jellyfin pod reads from it. It is mounted at
`/downloads` in NZBGet, Sonarr and Radarr (NZBGet's default `DestDir=/downloads`
works unmodified, paths match exactly so no remote path mapping is needed, and
imports hardlink within one filesystem) and read-only at `/data` in Jellyfin.
Add `/downloads/tv` as the Sonarr root folder and `/downloads/movies` as the
Radarr root folder; raw downloads land in the volume root and are imported
(hardlinked) into the library tree, which Jellyfin then serves from `/data`.

All other PVCs (per-app configs) have a single consumer and stay RWO.

Jellyfin writes temporary transcode segments to a disk-backed 50 GiB `emptyDir`
at `/config/cache/transcodes`. Its contents are removed with the pod. Before
deploying this mount for the first time, stop playback and clear stale files from
the existing directory on the config PVC; the mount would otherwise hide those
files without freeing their space.

## Before first sync

Seal the Proton VPN WireGuard private key into `templates/sealed-secret.yaml`
(see the comment there for the exact `kubeseal` commands). Until then the
deployment stays in `CreateContainerConfigError` — safe, but nothing downloads.

## Post-deploy setup (one-time, in web UIs)

Order matters loosely — set up indexers first so the *Arr apps can sync them.

1. **Prowlarr** (`https://prowlarr.internal.hermans-code.com`): add your Usenet
   indexers under *Indexers*, then *Settings → Apps*: add Sonarr (server URL
   `http://localhost:8989`, API key from Sonarr's *General* settings) and Radarr
   (`http://localhost:7878`) so Prowlarr syncs indexers to both.
2. **NZBGet** (`https://nzbget.internal.hermans-code.com`): add your Usenet
   provider(s) under *Settings → News servers* (a paid provider with good
   retention is required; NZBGet ships without one), then change the default
   credentials (*Settings → Security*, default user `nzbget`). Optionally add a
   category named `sonarr` so Sonarr jobs are grouped.
3. **Sonarr** (`https://sonarr.internal.hermans-code.com`): *Settings → Download
   Clients → NZBGet*: host `localhost`, port `6789`, the credentials from step 2,
   category `sonarr`. Add `/downloads/tv` as root folder.
4. **Radarr** (`https://radarr.internal.hermans-code.com`): same download client
   (host `localhost`, port `6789`); add `/downloads/movies` as root folder.
5. **Jellyfin** (`https://media.internal.hermans-code.com`): run the first-run
   wizard, then add libraries pointing at `/data/tv` and `/data/movies`.
6. **Seerr** (`https://seerr.internal.hermans-code.com`): in the setup wizard
   connect Jellyfin with URL `http://hermans-code-usenet-jellyfin:8096` (in-cluster
   Service DNS — Seerr runs in a different pod) and an API key from Jellyfin's
   *Dashboard → API Keys*; then link Sonarr (`http://localhost:8989`) and Radarr
   (`http://localhost:7878`) with root folders `/downloads/tv` / `/downloads/movies`.
   Requests flow Seerr → *Arr → NZBGet → import → Jellyfin.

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
- Jellyfin is deliberately outside the VPN pod: normal operation needs no
  internet (metadata fetches are optional), so its restarts never bounce the
  download stack and vice versa. The two pods share the media volume only
  through RWX storage.
- Seerr's config lives in `/app/config` (official image layout, not the
  linuxserver `/config` convention) — hence no `PUID`/`PGID` env for it.