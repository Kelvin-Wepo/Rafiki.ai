# Move Rafiki AI from Render to Alibaba Cloud

This guide is for one person doing the move by hand. The app will run on a single Ubuntu 22.04 server. The domain stays at HostAfrica. Email at HostAfrica must keep working, so mail DNS records are left alone.

Render config in this repo is still present on purpose. Remove it only after the new server has been serving `rafikiai.co.ke` without problems.

## 1. Choose the Alibaba product, region, and size

Use **Simple Application Server**, not a pile of separate cloud products. It is one Linux machine with a public IP, a disk, and a monthly traffic allowance. That is enough for this app, and it is the cheaper way to run a single server.

Alibaba does not have a Simple Application Server region in Kenya or South Africa. Among the regions that product actually offers outside mainland China, **Germany (Frankfurt)** is the closest practical choice for people in Kenya. Singapore, Malaysia, and Hong Kong are farther from Nairobi. UAE (Dubai) is closer still, but Dubai is an ECS region, not a Simple Application Server region. Pick Dubai only if you deliberately choose ECS and accept a more manual network setup.

Recommended size:

- Ubuntu 22.04
- **2 GB RAM**, 1 or 2 vCPU, **40 GB disk**

Why 2 GB is the smallest sensible size: the server runs Nginx, the React static files, the FastAPI backend (NumPy, SciPy, and the Google/ElevenLabs clients), and PostgreSQL. A 1 GB machine will swap heavily or kill the database. The setup script also adds 2 GB of swap as a safety net. If the machine is busy during voice use, move up to 4 GB. Do not start smaller than 2 GB.

On Simple Application Server, open the firewall for ports 22, 80, and 443 as well. The Ubuntu firewall from the setup script is not a substitute for the Alibaba console firewall.

If you choose ECS instead, use the same Ubuntu 22.04 image, a 2 GB instance, a public IP, and the security-group rules in the next section. Dubai (`me-east-1`) is the better ECS region for Kenya.

## 2. Open ports 22, 80, and 443

In the Alibaba console:

1. Open the server.
2. Open **Firewall** (Simple Application Server) or **Security group** (ECS).
3. Allow inbound TCP **22** (SSH), **80** (HTTP), and **443** (HTTPS).
4. Do not open 5432, 8000, or 5173 to the internet. Postgres and the API stay on the private Docker network.

Leave SSH restricted to your own IP if the console allows that.

## 3. Prepare the server, clone the repo, and fill in `.env`

SSH in as root, or as the default Alibaba user and then `sudo -i`.

```bash
apt-get update
apt-get install -y git
git clone https://github.com/Kelvin-Wepo/Rafiki.ai.git /opt/rafiki
cd /opt/rafiki
git checkout main   # after this migration pull request is merged
bash scripts/server-setup.sh
```

The setup script creates a `deploy` user, installs Docker and Compose, turns on UFW for ports 22/80/443, enables automatic security updates, adds 2 GB swap, and schedules daily database backups.

Copy the SSH key you will use for deploys into `/home/deploy/.ssh/authorized_keys` if it is not already there. Then log out and log back in as `deploy`.

```bash
cd /opt/rafiki
cp .env.example .env
nano .env
```

Fill in every secret the live app needs: Gemini, ElevenLabs, SMTP, Paystack, WhatsApp, and the rest. Generate new values for:

```bash
openssl rand -hex 32   # SECRET_KEY
openssl rand -hex 32   # SESSION_SECRET_KEY
openssl rand -hex 24   # POSTGRES_PASSWORD
```

Set:

- `DEBUG=false`
- `PUBLIC_DOMAIN=rafikiai.co.ke`
- `CERTBOT_EMAIL` to an address you read
- `CORS_ORIGINS=https://rafikiai.co.ke,https://www.rafikiai.co.ke`
- `PAYSTACK_CALLBACK_URL=https://rafikiai.co.ke/api/agencies/payments/webhook`
- `VITE_API_URL=` empty, so the browser talks to the same host

`docker compose up` needs the `.env` file to exist. Do not commit it.

PostgreSQL creates its user and password only the first time the `postgres_data` volume is empty. If you later change `POSTGRES_PASSWORD`, the old volume still has the old password. On a brand-new server this does not matter.

Start the stack:

```bash
cd /opt/rafiki
docker compose up -d --build
docker compose ps
curl -fsS http://127.0.0.1/health
```

## 4. Export the old Render database and import it

The app uses PostgreSQL. On Render, open the database and copy the external connection URL. If Render has already suspended the database, use the latest backup Render still lets you download. If there is no database left to export, skip this step: the backend creates empty tables on startup.

From your laptop, or from the new server if it can still reach Render:

```bash
# Replace the URL with the Render external database URL.
pg_dump --no-owner --format=plain "RENDER_DATABASE_URL" | gzip > rafiki-render.sql.gz
```

Copy the dump to the server, then import it into the Compose database:

```bash
cd /opt/rafiki
docker compose stop backend
gunzip -c rafiki-render.sql.gz | docker compose exec -T postgres psql -U rafiki -d rafiki
docker compose start backend
curl -fsS http://127.0.0.1/health
```

If the dump was taken with a different database user, the `--no-owner` flag keeps the import from failing on role names.

The backend also keeps some runtime files under `backend/data` (application JSON, booking JSON, chat sessions, and the optional Chroma folder). Those files are not in the Postgres dump. Copy them only if the old server still has them and you still need that history.

## 5. Test on the server IP before touching DNS

Find the public IP in the Alibaba console. From your laptop:

```bash
curl -fsS http://SERVER_IP/health
curl -I http://SERVER_IP/
```

Open `http://SERVER_IP/` in a browser. Check login, a text chat, and the microphone prompt. Microphone access on a raw IP over HTTP is often blocked by the browser; that is expected. The real microphone check happens after HTTPS is on.

Do not change HostAfrica DNS until `/health` returns `"status":"healthy"` on the IP.

## 6. Point HostAfrica DNS at the new server

Do this in the HostAfrica client area DNS manager for `rafikiai.co.ke`.

1. A day earlier if you can, lower the TTL on the records you are about to change. 300 seconds is enough.
2. Change the **A** record for `rafikiai.co.ke` so it points to the Alibaba server public IP.
3. Add or change the **A** record for `www` so it also points to that same IP.
4. Remove any old **CNAME** records that point at `onrender.com`, including `rafiki-frontend-gbp1.onrender.com` or similar.
5. **Do not edit MX, SPF, DKIM, DMARC, or any other mail records.** HostAfrica email must keep working.

Wait for DNS to propagate before requesting certificates.

## 7. Issue Let's Encrypt certificates after DNS has propagated

Check propagation from your laptop:

```bash
dig +short rafikiai.co.ke A
dig +short www.rafikiai.co.ke A
```

Both answers must be the Alibaba public IP. You can also use [https://dnschecker.org](https://dnschecker.org) and look for the same IP in several countries.

Then, on the server:

```bash
cd /opt/rafiki
bash scripts/init-letsencrypt.sh
curl -I https://rafikiai.co.ke/health
curl -I https://www.rafikiai.co.ke/
```

You want HTTPS on the main domain, and `www` should redirect to `https://rafikiai.co.ke`. HTTP should redirect to HTTPS.

Automatic renewal runs in the `certbot` container twice a day. Nginx reloads within about an hour after the certificate files change. To prove renewal works:

```bash
docker compose run --rm --entrypoint certbot certbot renew --dry-run --webroot -w /var/www/certbot
```

A successful dry run prints a congratulations or success line and does not replace the live certificate.

After HTTPS works, update webhook URLs that still point at Render:

- Paystack: `https://rafikiai.co.ke/api/agencies/payments/webhook`
- WhatsApp: `https://rafikiai.co.ke/whatsapp/webhook`

## 8. Rollback

If the new server misbehaves and Render is still available:

1. In HostAfrica, point the `rafikiai.co.ke` and `www` A records back to the previous values, or restore the old Render CNAME records if those were what you used.
2. Leave mail records unchanged.
3. Keep the Alibaba server running until you decide to destroy it. The database dump from step 4 is the copy of the old data.

If Render is already suspended, rollback means fixing the Alibaba server, not switching DNS back to a dead host. Keep the latest `backups/rafiki-*.sql.gz` file off the server as well.

To restore a local dump on the Alibaba server:

```bash
cd /opt/rafiki
docker compose stop backend
gunzip -c backups/rafiki-YYYYMMDD-HHMMSS.sql.gz | docker compose exec -T postgres psql -U rafiki -d rafiki
docker compose start backend
```

## 9. Monitoring and logs

Add a simple uptime check against:

```text
https://rafikiai.co.ke/health
```

Any free HTTPS checker is enough. Alert if the check fails or if the body does not contain `"status":"healthy"`.

On the server:

```bash
cd /opt/rafiki
docker compose ps
docker compose logs -f --tail=100 backend
docker compose logs -f --tail=100 nginx
docker compose logs -f --tail=50 postgres
```

`docker compose ps` should show `healthy` for postgres, backend, and nginx. If `/health` fails, read the backend logs first, then Nginx.

## GitHub Actions deploys

After the server is working, add these repository secrets:

- `DEPLOY_HOST`: the server public IP
- `DEPLOY_USER`: `deploy`
- `DEPLOY_SSH_KEY`: the private key whose public half is in `/home/deploy/.ssh/authorized_keys`
- `DEPLOY_PATH`: `/opt/rafiki` (optional; this is the default)

A push to `main` then pulls the code, rebuilds the containers, and fails the workflow if `/health` is not healthy.

The first deploy should still be done by hand, including DNS and certificates. The workflow does not change DNS and does not issue the first certificate.
