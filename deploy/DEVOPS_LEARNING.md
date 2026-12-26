# DevOps learning path with SocietyConnect

Each stage = build something real, then break it on purpose and fix it. Keep a notes file of
the commands you used and what went wrong.

## Where each topic shows up
| Topic | In this project |
|---|---|
| Linux basics | Ubuntu Server on the laptop: users, sudo, apt, systemd, nano, permissions, cron, logs |
| Containers | `Dockerfile`, images, layers, `docker compose`, volumes, networks |
| CI | GitHub Actions: `ci.yml` (tests) and `docker.yml` (container build + health check) |
| CD | Branch workflows that deploy over SSH or with a self-hosted runner |
| Networking (CCNA) | IP addressing, NAT, port forwarding, DNS, firewalls/ACLs, ports, TLS |
| Security | Secrets in `.env`, non-root container, least privilege, rate limits, firewall |
| Reliability | Health checks, restart policies, backups, restore drills, monitoring |
| Cloud (AWS) | EC2, security groups, Elastic IP, IAM, billing alerts, later Terraform |

## Stage 1: containers (this base, on `main`)
1. Read the `Dockerfile` line by line. Why two stages? Run `docker images` and compare the size
   of `societyconnect-api` with the `dotnet/sdk` image.
2. Run `docker compose up -d --build`. Run `docker compose ps`, `docker compose logs api`.
3. Look inside: `docker compose exec api sh` (what user are you? `id`), `docker compose exec db psql -U postgres societyconnect`, then `\dt` to list tables.
4. **Break it:** change `POSTGRES_PASSWORD` in `.env` after the first start and restart. What
   happens? Why? (Hint: the password is stored in the `db-data` volume the first time.) Fix it.
5. **Break it:** run `docker compose down -v`, start again. What data is gone? What was created again?
6. Open `.github/workflows/docker.yml`. Which steps does it run? Make the health check fail on
   purpose in a branch and watch CI go red.

## Stage 2: backups (a DevOps habit)
1. Run `scripts/backup.sh`, then `scripts/verify-backup.sh <file>`.
2. Create a complaint in the app, take a backup, delete the complaint, run `scripts/restore.sh`.
   Is the complaint back? This "restore drill" is the only proof a backup works.
3. Add the cron line. Check the log the next morning.

## Stage 3: the three deployments (one branch each)
- `deploy/local-tunnel`: laptop + Cloudflare Tunnel. Topics: systemd, tunnels, zero open ports.
- `deploy/cloud`: AWS EC2 + Caddy HTTPS + GitHub Actions deploy. Topics: SSH keys, security
  groups, Elastic IP, CD pipeline, billing alerts. Then rebuild it with Terraform.
- `deploy/port-forward`: laptop + router port forwarding + DuckDNS + Let's Encrypt. Topics: NAT,
  CGNAT, firewall rules (UFW), fail2ban, testing from outside your network.

## Habits to build from day one
- Never put a password in git. If you did, change the password (deleting the commit is not enough).
- Every change goes through a branch and a green CI run.
- Every service has a health check and a restart policy.
- Every backup is tested by a restore.
- Write down what you changed on the server, or better, put it in a script in git.

## AWS free account: protect your wallet first
Before creating anything: set a **billing budget with an email alert** (Billing, then Budgets,
for example 5 USD), and enable MFA on the root account. The free plan currently gives limited credits
for about 6 months (check the AWS Free Tier page for today's terms). Shut down or delete what you
are not using.
