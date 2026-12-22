# Mailstack Docker Compose (Opsi A)

Stack mail server terpadu dalam 1 `docker-compose.yml` yang mempertahankan arsitektur VPS saat ini:
**Postfix + Dovecot + PostfixAdmin + Roundcube + PostgreSQL**.

Semua layanan terhubung ke database `postfixadmin` yang sama, dengan format hash **`{SHA512-CRYPT}`** via `php_crypt` (tanpa error `doveadm stats-writer`).

---

## Arsitektur

```mermaid
flowchart LR
    Internet["Internet / Mail Client"] -->|"25, 465, 587"| Postfix["Postfix"]
    Internet -->|"143, 993"| Dovecot["Dovecot"]
    Browser["Browser (HTTPS)"] --> Nginx["Nginx Host"]
    Nginx -->|"127.0.0.1:8081"| PFA["PostfixAdmin"]
    Nginx -->|"127.0.0.1:8082"| RC["Roundcube"]

    RC -->|"IMAP :143"| Dovecot
    RC -->|"SMTP :587"| Postfix
    Postfix <-->|"private/auth & dovecot-lmtp"| Dovecot
    Dovecot --> VMail[("/var/vmail")]

    PFA -->|"read/write"| PG[("PostgreSQL")]
    RC -->|"read/write"| PG
    Postfix -->|"read-only (mailuser)"| PG
    Dovecot -->|"read-only (mailuser)"| PG
    Postfix -.->|"relay :587"| Brevo["Brevo SMTP Relay"]
```

---

## Struktur Folder

```text
mailstack/
├── docker-compose.yml              # Definisi 5 service (postgres, dovecot, postfix, postfixadmin, roundcube)
├── .env.example                    # Template variabel lingkungan & kredensial (salin ke .env)
├── .gitignore                      # Mencegah .env dan file backup ter-commit
├── README.md                       # Dokumentasi ini
├── postgres/
│   └── init/
│       └── 01-init-databases.sh    # Buat DB/user postfixadmin, roundcube, & mailuser (read-only)
├── dovecot/
│   ├── Dockerfile                  # Debian bookworm-slim + dovecot + pgsql + user vmail (5000:5000)
│   ├── entrypoint.sh               # Render template config dari env var
│   ├── dovecot.conf                # IMAP/LMTP, TLS, namespace, socket auth & lmtp
│   └── dovecot-sql.conf.ext        # Query auth & user ke tabel mailbox (postfixadmin)
├── postfix/
│   ├── Dockerfile                  # Debian bookworm-slim + postfix + postfix-pgsql + SASL
│   ├── entrypoint.sh               # Render main.cf, pgsql/*.cf, dan relayhost Brevo
│   ├── main.cf                     # Konfigurasi utama Postfix (TLS, SASL, virtual maps)
│   ├── master.cf                   # Service smtp (25), submission (587), smtps (465)
│   └── pgsql/
│       ├── domains.cf              # Lookup domain aktif
│       ├── mailboxes.cf            # Lookup mailbox aktif
│       └── aliases.cf              # Lookup alias aktif
├── roundcube/
│   └── config/
│       └── custom.inc.php          # Koneksi IMAP/SMTP internal ke container & bahasa id_ID
└── nginx/
    └── mailstack.conf.example      # Contoh reverse proxy HTTPS untuk Nginx host
```

---

## Cara Mengedit di Laptop (VS Code)

1. Tarik folder ini dari VPS ke laptop lokal:
   ```bash
   scp -r devops@<IP_VPS>:/home/devops/.gemini/antigravity/scratch/mailstack ./mailstack
   ```
2. Buka di VS Code:
   ```bash
   cd mailstack
   code .
   ```
3. Salin `.env.example` menjadi `.env` dan sesuaikan nilainya:
   ```bash
   cp .env.example .env
   ```
   > **Penting:** Untuk `POSTFIXADMIN_SETUP_PASSWORD` yang berisi karakter `$` (bcrypt hash), ganti setiap `$` menjadi `$$` di file `.env` agar Docker Compose tidak menganggapnya sebagai variabel.
   > Jangan pernah commit `.env` ke repository Git!

4. Setelah selesai diedit, kirim kembali ke VPS:
   ```bash
   rsync -avz --exclude '.git' --exclude 'backups' ./mailstack/ devops@<IP_VPS>:~/mailstack/
   ```

---

## Panduan Migrasi Aman dari VPS Native ke Docker

> Lakukan semua langkah di bawah **hanya ketika Anda siap pindah**. Jangan hapus database maupun file `/var/vmail` lama sebelum semuanya teruji.

### 1. Backup data lama di VPS
```bash
mkdir -p ~/mailstack-backup
sudo -u postgres pg_dump -Fc postfixadmin > ~/mailstack-backup/postfixadmin.dump
sudo -u postgres pg_dump -Fc roundcube    > ~/mailstack-backup/roundcube.dump
sudo tar czf ~/mailstack-backup/vmail.tar.gz -C /var vmail
```

### 2. Pastikan `.env` di VPS sudah lengkap
```bash
cd ~/mailstack
cp .env.example .env
nano .env
```
Pastikan path berikut sesuai di VPS:
- `VMAIL_PATH=/var/vmail`
- `LETSENCRYPT_PATH=/etc/letsencrypt`
- `TLS_CERT_FILE=/etc/letsencrypt/live/mail.lstechnology.biz.id/fullchain.pem`
- `TLS_KEY_FILE=/etc/letsencrypt/live/mail.lstechnology.biz.id/privkey.pem`

### 3. Validasi syntax Compose & nyalakan PostgreSQL dulu
```bash
docker compose config --quiet && echo "CONFIG VALID"
docker compose up -d postgres
```

### 4. Restore database lama (`postfixadmin` & `roundcube`)
Tunggu sampai `mailstack-postgres` berstatus `healthy`, lalu jalankan:
```bash
# Restore PostfixAdmin
docker compose exec -T postgres pg_restore -U postgres -d postfixadmin --clean --if-exists \
  < ~/mailstack-backup/postfixadmin.dump

# Restore Roundcube
docker compose exec -T postgres pg_restore -U postgres -d roundcube --clean --if-exists \
  < ~/mailstack-backup/roundcube.dump

# Pastikan mailuser punya hak SELECT ke tabel hasil restore
docker compose exec -T postgres psql -U postgres -d postfixadmin -c "
  GRANT CONNECT ON DATABASE postfixadmin TO mailuser;
  GRANT USAGE ON SCHEMA public TO mailuser;
  GRANT SELECT ON ALL TABLES IN SCHEMA public TO mailuser;
"
```

### 5. Cutover (hentikan service host agar port tidak bentrok)
```bash
sudo systemctl stop postfix dovecot
sudo systemctl disable postfix dovecot
```

### 6. Build & jalankan seluruh stack
```bash
docker compose up -d --build
docker compose ps
```

### 7. Update Nginx host (reverse proxy ke container)
Salin `nginx/mailstack.conf.example` ke `/etc/nginx/sites-available/`, sesuaikan domain jika perlu, aktifkan, lalu reload:
```bash
sudo nginx -t && sudo systemctl reload nginx
```

---

## Verifikasi Setelah Jalan

```bash
# 1. Status container
docker compose ps

# 2. Uji query Postfix langsung ke database container
docker compose exec postfix postmap -q lstechnology.biz.id pgsql:/etc/postfix/pgsql/domains.cf
docker compose exec postfix postmap -q admin@lstechnology.biz.id pgsql:/etc/postfix/pgsql/mailboxes.cf
docker compose exec postfix postmap -q admin@lstechnology.biz.id pgsql:/etc/postfix/pgsql/aliases.cf

# 3. Uji lookup user Dovecot
docker compose exec dovecot doveadm user admin@lstechnology.biz.id

# 4. Lihat log real-time
docker compose logs -f postfix dovecot
```

Setelah itu coba:
1. Login ke **PostfixAdmin** (`https://mailadmin.lstechnology.biz.id`).
2. Login ke **Roundcube** (`https://webmail.lstechnology.biz.id`).
3. Kirim dan terima 1 email uji (masuk & keluar).

---

## Catatan Penting

- **Skema Enkripsi Password:**
  `POSTFIXADMIN_ENCRYPT=php_crypt:SHA512:5000:{SHA512-CRYPT}` dipilih agar:
  - Menghasilkan format `{SHA512-CRYPT}$6$...` yang kompatibel penuh dengan Dovecot.
  - Tetap bisa memverifikasi hash lama (`$1$...` maupun `{SHA512-CRYPT}$6$...`).
  - Menghindari error `net_connect_unix(/run/dovecot/stats-writer): Permission denied` pada `doveadm pw`.
- **Sinkronisasi UID/GID `/var/vmail`:**
  User `vmail` di container Dovecot dibuat dengan UID `5000` dan GID `5000`, sama dengan setup native VPS.
- **Sertifikat TLS (Let's Encrypt):**
  Saat sertifikat diperbarui di host (Certbot), cukup jalankan reload agar container memuat sertifikat terbaru:
  ```bash
  docker compose exec postfix postfix reload
  docker compose exec dovecot doveadm reload
  ```
- **Menggunakan PostgreSQL Host (Alternatif):**
  Jika suatu saat ingin tetap memakai PostgreSQL host (bukan container `postgres`), hapus service `postgres` dari `docker-compose.yml` dan arahkan `DB_HOST`, `POSTFIXADMIN_DB_HOST`, serta `ROUNDCUBEMAIL_DB_HOST` ke IP gateway Docker (biasanya `172.17.0.1`).

---

## Backup & Rollback

### Backup Rutin Container
```bash
mkdir -p backups
docker compose exec -T postgres pg_dump -U postgres -Fc postfixadmin > backups/postfixadmin_$(date +%F).dump
docker compose exec -T postgres pg_dump -U postgres -Fc roundcube    > backups/roundcube_$(date +%F).dump
```

### Rollback Cepat ke VPS Native
Jika ada masalah saat cutover dan ingin kembali ke setup native dalam hitungan detik:
```bash
cd ~/mailstack && docker compose down
sudo systemctl enable --now postfix dovecot
```
Data `/var/vmail` dan database PostgreSQL host tidak pernah dihapus selama proses migrasi.

---

## Troubleshooting Singkat

| Gejala | Cek / Solusi |
|---|---|
| `bind: address already in use` | Service host masih memakai port `25/143/465/587/993`. Jalankan `sudo systemctl stop postfix dovecot`. |
| PostfixAdmin gagal login / password error | Pastikan `POSTFIXADMIN_ENCRYPT=php_crypt:SHA512:5000:{SHA512-CRYPT}` di `.env`, lalu reset password admin via CLI: `docker compose exec postfixadmin php /var/www/html/scripts/postfixadmin-cli admin update <email>`. |
| Permission denied di `/var/vmail` | Jalankan `sudo chown -R 5000:5000 /var/vmail` di host. |
| Postfix tidak bisa konek ke Dovecot LMTP/auth | Cek volume `dovecot_sockets` dengan `docker compose exec postfix ls -la /var/spool/postfix/private/`. |
| Sertifikat TLS tidak terbaca | Pastikan symlink `/etc/letsencrypt/live/...` dan targetnya di `/etc/letsencrypt/archive/...` ikut ter-mount (mount induk `/etc/letsencrypt`, bukan subfolder `live/` saja). |

---

## CI/CD Auto-Deploy (GitHub Actions)

Workflow tersedia di [`.github/workflows/mailstack-deploy.yml`](.github/workflows/mailstack-deploy.yml) dengan 3 tahap:

1. **Validate Configuration** (`validate`): cek `.env` tidak ter-commit, cek kelengkapan file konfigurasi, `docker compose config --quiet`, `bash -n`, `shellcheck`, dan `php -l` pada config Roundcube.
2. **Build & Test Services** (`build-and-test`): build image custom `dovecot` dan `postfix`, uji render template + `doveconf -n` (Dovecot), `postfix check` + `postconf -n` (Postfix + relay SASL), serta smoke test `postgres/init/01-init-databases.sh` pada `postgres:16-alpine`.
3. **Deploy to VPS** (`deploy`): berjalan otomatis saat push ke branch `main` (atau manual via `workflow_dispatch`). Sinkronisasi file via `rsync` (tanpa menimpa `.env`, `backups/`, `data/`, `*.sql*`), validasi `docker compose config`, pull image upstream, `docker compose up -d --build --remove-orphans`, tunggu healthcheck (`postgres`, `dovecot`, `postfix`), dan verifikasi `postfix check` + `doveconf -n`.

### GitHub Secrets yang Dibutuhkan

Atur di **Settings → Environments → `mail server` → Environment secrets**:

| Secret | Wajib | Keterangan |
|---|---|---|
| `VPS_HOST` | Ya | IP atau domain VPS |
| `VPS_USER` | Ya | User SSH (mis. `devops`) |
| `VPS_SSH_KEY` | Ya | Private SSH key untuk login ke VPS |
| `VPS_PORT` | Tidak | Port SSH (default: `22`) |
| `DEPLOY_PATH` | Tidak | Direktori mailstack di VPS (default: `~/mailstack`) |
