# Deploying SocietyConnect with Docker

This is the shared base. The deployment branches (`deploy/local-tunnel`, `deploy/cloud`,
`deploy/port-forward`) add only what is different: how the internet reaches the server.

## What is in the box
| File | Purpose |
|---|---|
| `Dockerfile` | Builds the API into a small image (two stages: build, then run) |
| `docker-compose.yml` | Runs the API and PostgreSQL together, with volumes so data survives restarts |
| `.env.example` | Settings template. Copy to `.env`. The real `.env` is never committed. |
| `scripts/backup.sh` | Saves the database to `backups/`, keeps 30 days |
| `scripts/restore.sh` | Puts a backup back (deletes current data, asks first) |
| `scripts/verify-backup.sh` | Proves a backup works, without touching live data |
| `.github/workflows/docker.yml` | CI: builds the image, starts the stack, checks health and login, backs up and verifies |
| `GET /health` | Returns `{"status":"ok"}` when the API and database are up |

## Try it on the Ubuntu laptop (about 20 minutes)
### 1. Install Docker (once)
    curl -fsSL https://get.docker.com -o get-docker.sh
    less get-docker.sh          # read it first: never run a script you have not looked at
    sudo sh get-docker.sh
    sudo usermod -aG docker $USER
    # log out and back in, then:
    docker run --rm hello-world
    docker compose version

### 2. Get the code and configure it
    sudo apt update && sudo apt install -y git
    git clone https://github.com/<your-user>/SocietyConnect.git
    cd SocietyConnect
    cp .env.example .env
    nano .env                   # set a real POSTGRES_PASSWORD and your admin details
    chmod 600 .env              # only you can read it

### 3. Start
    docker compose up -d --build
    docker compose ps                    # both services should be "running"/"healthy"
    docker compose logs -f api           # Ctrl+C to leave; look for "Created the first society"
    curl http://localhost:8080/health    # {"status":"ok"}

Log in with the admin phone and password from `.env`. The app asks the admin to choose a new
password at first login. There are NO demo accounts in production mode.

### 4. Daily backups with cron
    chmod +x scripts/*.sh
    scripts/backup.sh                    # try it once by hand
    ls -lh backups/
    scripts/verify-backup.sh "$(ls -1t backups/*.dump | head -n 1)"
    crontab -e
Add this line (every night at 2 AM; change the path to your folder):

    0 2 * * * /home/<you>/SocietyConnect/scripts/backup.sh >> /home/<you>/backup.log 2>&1

A backup that is only on the same disk is not enough. Copy `backups/` to another disk or
machine too (for example `rsync -av backups/ /media/usb/societyconnect/`).

### 5. Update to a new version
    cd SocietyConnect
    scripts/backup.sh                    # always back up first
    git pull
    docker compose up -d --build         # database changes are applied on start
    curl http://localhost:8080/health

### 6. Useful commands
    docker compose ps                    # what is running
    docker compose logs --tail 100 api   # recent API log
    docker compose restart api
    docker compose down                  # stop (data is kept)
    docker compose down -v               # stop AND DELETE all data. Careful!
    docker stats                         # CPU and memory use

## Pointing the phone app at it
Until you have a domain and HTTPS, test on your own Wi-Fi: the API is published on `127.0.0.1:8080`
only, so for a quick test change the port line in `docker-compose.yml` to `"8080:8080"`, open port 8080
on the laptop's firewall (`sudo ufw allow 8080/tcp`) and type `http://<laptop IP>:8080` in the app.
Put that line back afterwards. For real use, each deployment branch adds a proxy with HTTPS in front.

## Security rules of this base
- PostgreSQL has no published port: only the API container can reach it.
- The API port is bound to 127.0.0.1: only a proxy on the same machine can reach it.
- The real `.env` and `backups/` are git-ignored. Never commit passwords.
- Production mode has no demo accounts. The first admin comes from the Bootstrap settings.
