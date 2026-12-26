# Branch `deploy/cloud`: SocietyConnect on AWS

Result: the app runs on an AWS server with HTTPS, reachable from anywhere, and every push to this
branch deploys automatically.

```
phone ──HTTPS──> AWS EC2 (Ubuntu) ──> Caddy (80/443) ──> API (8080) ──> PostgreSQL
                  security group + ufw      auto certificate     Docker network only
```

## What you will learn
Cloud networking (VPC, security groups, public IP), SSH keys, Linux server setup, Docker in
production, reverse proxy + TLS, CI/CD over SSH, secrets, cost control.

## Before you start: protect your wallet
1. Turn on **MFA** for the AWS root user (Security credentials).
2. Billing > **Budgets** > create a monthly cost budget of about $5 with an email alert.
3. Check today's free-tier terms in the Billing console. They change, and credits expire.

## Step 1. Create the server (AWS console, region Asia Pacific (Mumbai) `ap-south-1`)
1. EC2 > **Launch instance**. Name: `societyconnect`.
2. Image: **Ubuntu Server 24.04 LTS**.
3. Type: the **free-tier eligible** one (shown in the list, usually `t3.micro` or `t2.micro`, 1 GB RAM).
4. Key pair: create `societyconnect-key` (type ed25519, `.pem`). Save it safely; you cannot download it again.
5. Network settings > create a security group allowing: **SSH (22) from "My IP"**, **HTTP (80)** and
   **HTTPS (443)** from anywhere. Never open 5432 or 8080.
6. Storage: 20 GB gp3 is plenty.
7. Launch.

## Step 2. Give it a fixed address
EC2 > **Elastic IPs** > Allocate > Associate with the instance. Without this the public IP changes
on every stop/start. (An Elastic IP attached to a running instance is free; unattached ones are billed.
Release it if you delete the server.)

## Step 3. Choose a hostname (no domain needed)
Replace the dots of your IP with dashes and add `.sslip.io`. Example: IP `13.232.10.20` becomes
`13-232-10-20.sslip.io`. It resolves to your IP and Let's Encrypt will issue a certificate for it.
Later you can buy a real domain and only change `DOMAIN` in `.env`.

## Step 4. Log in and prepare the server
From your PC (PowerShell; the key file path is yours):
```
ssh -i C:\path\societyconnect-key.pem ubuntu@YOUR_IP
```
On the server:
```
git clone https://github.com/YOUR_USER/YOUR_REPO.git SocietyConnect
cd SocietyConnect
git checkout deploy/cloud
bash deploy/cloud/setup-server.sh
exit
```
Log in again so the docker group takes effect.

## Step 5. Configure and start
```
cd ~/SocietyConnect
cp .env.example .env
nano .env
```
Set a long random `POSTGRES_PASSWORD` (letters and digits), your `BOOTSTRAP_*` values and add a line:
```
DOMAIN=13-232-10-20.sslip.io
```
Start it (the first build takes several minutes on a 1 GB server, thanks to the swap file):
```
docker compose -f docker-compose.yml -f docker-compose.cloud.yml up -d --build
docker compose -f docker-compose.yml -f docker-compose.cloud.yml logs -f caddy
```
Open `https://YOUR-HOSTNAME/health` in a browser: you should see a healthy response with a valid padlock.
In the app, the server address is `https://YOUR-HOSTNAME`. (The debug manifest's cleartext setting is
no longer needed, because this is HTTPS.)

## Step 6. Automatic deployment
1. Create a **separate** deploy key on your PC: `ssh-keygen -t ed25519 -f deploy_key -C github-deploy`
2. Append `deploy_key.pub` to `~/.ssh/authorized_keys` on the server.
3. GitHub repo > Settings > Secrets and variables > Actions > add `SERVER_HOST` (the IP),
   `SERVER_USER` (`ubuntu`) and `SERVER_SSH_KEY` (the whole content of `deploy_key`).
4. Delete `deploy_key` from your PC afterwards. The server needs read access to the repo: if it is
   private, add a read-only deploy key or use a personal access token in the clone URL.
5. Push any change to `deploy/cloud` and watch Actions > **Deploy to AWS**.

## Step 7. Backups
```
cd ~/SocietyConnect && scripts/backup.sh
```
Add the cron line from `deploy/README.md`. Then copy a dump off the server (`scp`) and run
`scripts/verify-backup.sh` on it. A backup you never restored is only a hope.

## Exercises
1. Stop the instance from the console, start it again: does the site still work? (Why does the Elastic IP matter?)
2. Open port 8080 in the security group and try `http://IP:8080`. Why is it still closed? (Compose binds to 127.0.0.1.) Close the rule again.
3. `sudo ufw status` and `docker compose ps`: draw which layer blocks what.
4. Read `docker compose logs caddy`: find the line where the certificate is issued.
5. Break the deploy on purpose (a typo in `docker-compose.cloud.yml`), read the failed run, fix it.
6. Check `free -h`. What would you change if the app became slow? (Bigger instance, RDS database.)

## Where this goes next
Terraform to create the server from code, RDS instead of the Postgres container, CloudWatch alarms,
a real domain with Route 53.
