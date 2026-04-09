# PDDikti Dosen Explorer — Panduan Deploy ke VPS Baru

## Kondisi Setup

| Komponen | Detail |
|----------|--------|
| VPS | Ubuntu 24.04.2 LTS x86_64 — KVM/QEMU |
| CPU | AMD EPYC 9354P (2 core) |
| RAM | ~8 GB |
| VPS IP | `31.97.60.1` (public IP) |
| Backend | FastAPI + MySQL (async) — port ditentukan setelah cek port kosong |
| Frontend | Flutter Web — sudah deploy ke Vercel (`pddikti-scrapping-web.vercel.app`) |
| Domain API | `api-pddikti-scrapping.widiyanto.web.id` |
| Nginx | Sudah terinstall di VPS (shared dengan projek lain) |
| Cloudflare | DNS proxy aktif — traffic masuk via Cloudflare |

## Urutan Langkah

1. **Langkah 1** — Install dependencies sistem (Python, MySQL)
2. **Langkah 2** — Clone repo & setup backend
3. **Langkah 3** — Konfigurasi Nginx reverse proxy
4. **Langkah 4** — Konfigurasi Cloudflare DNS
5. **Langkah 5** — Update URL frontend (jika domain berubah)
6. **Langkah 6** — Verifikasi

---

## Langkah 1: Install Dependencies Sistem

### 1a. Update sistem & install package dasar

```bash
sudo apt update && sudo apt upgrade -y
sudo apt install python3 python3-venv python3-pip python3-full git curl -y
```

### 1b. Install MySQL Server

```bash
sudo apt install mysql-server -y
sudo systemctl start mysql
sudo systemctl enable mysql
```

### 1c. Secure MySQL (opsional tapi disarankan)

```bash
sudo mysql_secure_installation
# Set root password, hapus anonymous user, disallow remote root, hapus test db → semua Y
```

### 1d. Buat database & user

```bash
sudo mysql -u root -p
```

```sql
CREATE DATABASE pddikti_explorer CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER 'pddikti_user'@'localhost' IDENTIFIED BY 'GANTI_PASSWORD_KUAT';
GRANT ALL PRIVILEGES ON pddikti_explorer.* TO 'pddikti_user'@'localhost';
FLUSH PRIVILEGES;
EXIT;
```

> Ganti `GANTI_PASSWORD_KUAT` dengan password yang kuat. Ingat password ini untuk `.env` nanti.

---

## Langkah 1.5: Cari Port Kosong Dulu (Wajib)

Jangan pakai port `8000` karena sudah terpakai di VPS kamu.
Pilih salah satu port kosong, lalu simpan sebagai nilai manual:

`PORT_BACKEND=ISI_PORT_KOSONG`

Cek port yang sudah dipakai:

```bash
sudo ss -tulnp
```

Cek beberapa kandidat port umum aplikasi:

```bash
for p in 8001 8002 8010 8080 8081 8090 9000 9001; do
    ss -tuln | grep -q ":$p " && echo "$p TERPAKAI" || echo "$p KOSONG"
done
```

Verifikasi final port pilihan kamu benar-benar kosong:

```bash
ss -tuln | grep :PORT_BACKEND
```

Kalau output kosong, berarti port itu aman dipakai.

---

## Langkah 2: Clone Repo & Setup Backend

### 2a. Clone repository

```bash
cd /home/mahasiswa
git clone https://github.com/akhdanyafi/api_pddikti_scrapping.git
cd api_pddikti_scrapping
```

> Atau kalau sudah ada, `git pull` saja.

### 2b. Buat virtual environment & install dependencies

```bash
python3 -m venv venv
source venv/bin/activate
pip install -r requirements.txt
```

### 2c. Konfigurasi `.env`

```bash
cp .env.example .env
nano .env
```

Isi file `.env`:

```env
DB_HOST=localhost
DB_PORT=3306
DB_USER=pddikti_user
DB_PASSWORD=GANTI_PASSWORD_KUAT
DB_NAME=pddikti_explorer

JWT_SECRET=GANTI_DENGAN_STRING_RANDOM
JWT_ALGORITHM=HS256
JWT_EXPIRE_MINUTES=480

INACTIVITY_TIMEOUT=1800

ADMIN_USERNAME=admin
ADMIN_PASSWORD=GANTI_PASSWORD_ADMIN

CORS_ORIGINS=https://pddikti-scrapping-web.vercel.app
```

Generate `JWT_SECRET`:

```bash
python3 -c "import secrets; print(secrets.token_hex(32))"
```

Copy hasilnya lalu paste ke nilai `JWT_SECRET` di `.env`.

### 2d. Test jalankan manual dulu

```bash
source venv/bin/activate
uvicorn main:app --host 127.0.0.1 --port PORT_BACKEND
```

Kalau muncul `Uvicorn running on http://127.0.0.1:PORT_BACKEND` tanpa error, berarti beres. Stop pakai Ctrl+C.

### 2e. Setup Supervisor (auto-start saat boot)

```bash
sudo apt install supervisor -y
sudo mkdir -p /var/log/pddikti
```

Buat config file:

```bash
sudo nano /etc/supervisor/conf.d/pddikti.conf
```

Isi:

```ini
[program:pddikti-backend]
command=/home/mahasiswa/api_pddikti_scrapping/venv/bin/uvicorn main:app --host 127.0.0.1 --port PORT_BACKEND --workers 2
directory=/home/mahasiswa/api_pddikti_scrapping
user=root
autostart=true
autorestart=true
redirect_stderr=true
stdout_logfile=/var/log/pddikti/backend.log
stdout_logfile_maxbytes=10MB
stdout_logfile_backups=5
environment=PATH="/home/mahasiswa/api_pddikti_scrapping/venv/bin"
```

> Sesuaikan path kalau repo di-clone ke lokasi lain.

Aktifkan:

```bash
sudo supervisorctl reread
sudo supervisorctl update
sudo supervisorctl start pddikti-backend
sudo supervisorctl status pddikti-backend
```

Output harus `RUNNING`. Kalau `BACKOFF` atau `FATAL`, lihat log:

```bash
sudo tail -30 /var/log/pddikti/backend.log
```

---

## Langkah 3: Konfigurasi Nginx Reverse Proxy

VPS ini sudah punya Nginx berjalan untuk projek lain. Tinggal tambah config baru.

### 3a. Buat config Nginx untuk API PDDikti

```bash
sudo nano /etc/nginx/sites-available/pddikti-api
```

Isi:

```nginx
server {
    listen 80;
    server_name api-pddikti-scrapping.widiyanto.web.id;

    location / {
        proxy_pass http://127.0.0.1:PORT_BACKEND;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_cache_bypass $http_upgrade;
        proxy_read_timeout 86400;
    }
}
```

> `proxy_read_timeout 86400` penting supaya WebSocket untuk live scraping log tidak timeout.

### 3b. Aktifkan config & reload Nginx

```bash
sudo ln -s /etc/nginx/sites-available/pddikti-api /etc/nginx/sites-enabled/
sudo nginx -t
sudo systemctl reload nginx
```

`nginx -t` harus output `syntax is ok` dan `test is successful`.

### 3c. Test dari VPS

```bash
curl -I http://localhost:PORT_BACKEND/api/health
curl -I http://localhost:80 -H "Host: api-pddikti-scrapping.widiyanto.web.id"
```

Kedua command harus return `HTTP/1.1 200 OK`.

---

## Langkah 4: Konfigurasi DNS di Cloudflare

### 4a. Buat/Update DNS record di Cloudflare Dashboard

1. Login ke [Cloudflare Dashboard](https://dash.cloudflare.com) → pilih domain `widiyanto.web.id`
2. Masuk ke **DNS → Records**
3. Buat atau edit record:
   - Type: **A**
   - Name: **api-pddikti-scrapping**
   - Content: **31.97.60.1** (IP VPS baru)
   - Proxy status: **Proxied** (orange cloud)
   - TTL: **Auto**
4. Klik **Save**

> Karena VPS baru punya public IP langsung, pakai **A record** ke IP VPS (bukan CNAME ke tunnel seperti sebelumnya).

### 4b. SSL/TLS Mode

Di Cloudflare Dashboard → **SSL/TLS → Overview**:
- Pastikan mode **Flexible** atau **Full**
- **Flexible** sudah cukup karena Cloudflare → Nginx via HTTP di port 80
- Kalau mau **Full**, perlu setup SSL di Nginx juga (Let's Encrypt)

### 4c. WebSocket Support

WebSocket sudah didukung otomatis oleh Cloudflare proxy. Tidak perlu setting tambahan.

---

## Langkah 5: Update URL Frontend (Jika Domain Berubah)

Kalau domain API tetap `api-pddikti-scrapping.widiyanto.web.id`, **tidak perlu ubah apapun** — frontend sudah pointing ke sana.

Kalau domain berubah, edit di mesin lokal:

File: `lib/services/api_service.dart`

```dart
static const String baseUrl = 'https://DOMAIN-BARU-KAMU';
```

Lalu rebuild & redeploy:

```bash
flutter build web --web-renderer html --release
cd build/web
vercel --prod
```

---

## Langkah 6: Verifikasi

### Cek semua service di VPS

```bash
# Backend status
sudo supervisorctl status pddikti-backend

# Nginx status
sudo systemctl status nginx

# Port backend listening
ss -tlnp | grep PORT_BACKEND

# Test API langsung
curl http://localhost:PORT_BACKEND/api/health

# Test lewat Nginx
curl http://localhost -H "Host: api-pddikti-scrapping.widiyanto.web.id" -I
```

### Test dari luar VPS

```bash
curl https://api-pddikti-scrapping.widiyanto.web.id/api/health
curl https://api-pddikti-scrapping.widiyanto.web.id/api/auth/check-lock
```

### Test frontend

1. Buka URL Vercel → halaman login harus muncul
2. Login → pastikan bisa terhubung ke backend
3. Coba fitur scraping → WebSocket live log harus berjalan

---

## Maintenance

### Update backend setelah ada perubahan kode

```bash
cd /home/mahasiswa/api_pddikti_scrapping
git pull
source venv/bin/activate
pip install -r requirements.txt  # kalau ada dependency baru
sudo supervisorctl restart pddikti-backend
```

### Cek log backend

```bash
# Realtime
tail -f /var/log/pddikti/backend.log

# 50 baris terakhir
tail -50 /var/log/pddikti/backend.log
```

### Restart service

```bash
# Restart backend
sudo supervisorctl restart pddikti-backend

# Restart Nginx
sudo systemctl reload nginx
```

### Redeploy frontend (di mesin lokal)

```bash
flutter build web --web-renderer html --release
cd build/web
vercel --prod
```

---

## Troubleshooting

### 502 Bad Gateway
- Cek backend running: `sudo supervisorctl status pddikti-backend`
- Cek port listening: `ss -tlnp | grep PORT_BACKEND`
- Cek Nginx error log: `tail -20 /var/log/nginx/error.log`
- Test langsung: `curl http://localhost:PORT_BACKEND/api/health`

### Backend BACKOFF/FATAL di Supervisor
- Cek log: `tail -30 /var/log/pddikti/backend.log`
- Cek path di config: `cat /etc/supervisor/conf.d/pddikti.conf`
- Pastikan venv ada: `ls /home/mahasiswa/api_pddikti_scrapping/venv/bin/uvicorn`

### MySQL connection refused
- Cek MySQL running: `sudo systemctl status mysql`
- Test login: `mysql -u pddikti_user -p pddikti_explorer`
- Cek `.env` password cocok dengan yang dibuat di MySQL

### WebSocket tidak konek
- Pastikan `proxy_read_timeout 86400` ada di Nginx config
- Pastikan Cloudflare proxy (orange cloud) aktif
- Cek browser console untuk error WebSocket
