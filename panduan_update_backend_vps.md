# PDDikti Dosen Explorer — Panduan Update Backend ke VPS

Panduan ini khusus untuk update backend yang sudah pernah terpasang di VPS.
Fokusnya bukan setup dari nol, tapi alur aman untuk pull perubahan terbaru, install dependency, restart service, dan verifikasi sampai API hidup lagi.

Asumsi setup VPS saat ini:

- Repo backend ada di `/home/mahasiswa/YAFI-PROJ/api_pddikti_scrapping`
- Service backend dijalankan via `supervisor` dengan nama `pddikti-backend`
- Backend bind ke `127.0.0.1:8017`
- Nginx reverse proxy ada di `/etc/nginx/sites-available/pddikti-api`
- Domain API adalah `https://api-pddikti-scrapping.widiyanto.web.id`

Kalau nanti port backend berubah, sesuaikan `8017` di file supervisor dan Nginx.

---

## 1. Masuk ke VPS dan buka folder backend

```bash
cd /home/mahasiswa/YAFI-PROJ/api_pddikti_scrapping
```

Cek posisi repo dulu:

```bash
pwd
ls
```

---

## 2. Tarik update code terbaru

Kalau branch utamanya `main`:

```bash
git checkout main
git pull origin main
```

Kalau branch yang dipakai bukan `main`, sesuaikan nama branch.

Kalau mau lihat perubahan dulu sebelum pull:

```bash
git fetch
git log --oneline HEAD..origin/main
```

---

## 3. Aktifkan virtualenv dan update dependency

```bash
source venv/bin/activate
pip install -r requirements.txt
```

Karena backend ini pakai `passlib[bcrypt]`, pastikan versi `bcrypt` yang terpasang kompatibel.
Di repo saat ini dependency aman yang dipakai adalah:

- `passlib[bcrypt]==1.7.4`
- `bcrypt==4.0.1`

Cek versi yang terpasang:

```bash
pip show passlib
pip show bcrypt
```

Kalau ada error hashing password saat startup, force install versi aman:

```bash
pip install --force-reinstall "bcrypt==4.0.1"
```

---

## 4. Cek file `.env`

Jangan commit `.env` ke repo. File ini harus dicek langsung di VPS:

```bash
nano /home/mahasiswa/YAFI-PROJ/api_pddikti_scrapping/.env
```

Minimal pastikan bagian berikut benar:

```env
DB_HOST=127.0.0.1
DB_PORT=3306
DB_USER=kneks_user
DB_PASSWORD=ISI_PASSWORD_DATABASE
DB_NAME=pddikti_explorer

JWT_SECRET=ISI_SECRET_RANDOM_YANG_PANJANG
JWT_ALGORITHM=HS256
JWT_EXPIRE_MINUTES=480

INACTIVITY_TIMEOUT=1800

ADMIN_USERNAME=admin
ADMIN_PASSWORD=admin123

CORS_ORIGINS=https://pddikti-scrapping-web.vercel.app
```

Catatan penting:

- `DB_HOST` sebaiknya `127.0.0.1`, bukan `localhost`
- `ADMIN_PASSWORD` jangan terlalu panjang atau aneh saat debugging
- Untuk testing Flutter web dari lokal, tambahkan origin localhost ke `CORS_ORIGINS`

Contoh CORS untuk production + local dev:

```env
CORS_ORIGINS=https://pddikti-scrapping-web.vercel.app,http://localhost:3000,http://127.0.0.1:3000
```

Kalau lagi troubleshooting cepat, sementara bisa pakai:

```env
CORS_ORIGINS=*
```

Tapi jangan dibiarkan permanen untuk production.

---

## 5. Test koneksi database

Sebelum restart backend, tes MySQL dulu:

```bash
mysql -h 127.0.0.1 -P 3306 -u kneks_user -p pddikti_explorer -e "SELECT 1;"
```

Kalau hasilnya gagal login, berarti masalah ada di user/password database, bukan di FastAPI.

Kalau perlu bikin ulang user database:

```bash
sudo mysql -u root -p
```

Lalu jalankan:

```sql
CREATE DATABASE IF NOT EXISTS pddikti_explorer CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

DROP USER IF EXISTS 'kneks_user'@'localhost';
DROP USER IF EXISTS 'kneks_user'@'127.0.0.1';

CREATE USER 'kneks_user'@'localhost' IDENTIFIED WITH mysql_native_password BY 'GANTI_PASSWORD_DB';
CREATE USER 'kneks_user'@'127.0.0.1' IDENTIFIED WITH mysql_native_password BY 'GANTI_PASSWORD_DB';

GRANT ALL PRIVILEGES ON pddikti_explorer.* TO 'kneks_user'@'localhost';
GRANT ALL PRIVILEGES ON pddikti_explorer.* TO 'kneks_user'@'127.0.0.1';

FLUSH PRIVILEGES;
EXIT;
```

Setelah itu samakan lagi password di `.env`.

---

## 6. Test backend manual sebelum restart service

Jalankan backend manual dulu supaya error langsung kelihatan:

```bash
source venv/bin/activate
uvicorn main:app --host 127.0.0.1 --port 8017
```

Kalau startup sukses, harus muncul log semacam:

```text
Uvicorn running on http://127.0.0.1:8017
```

Lalu test health endpoint dari terminal lain:

```bash
curl http://127.0.0.1:8017/api/health
```

Kalau sudah balas JSON:

```json
{"status":"ok"}
```

stop manual server dengan `Ctrl+C`.

Kalau gagal startup, jangan lanjut ke supervisor dulu. Perbaiki error yang muncul.

---

## 7. Cek config Supervisor

Edit config service:

```bash
sudo nano /etc/supervisor/conf.d/pddikti.conf
```

Isi yang aman untuk setup kamu sekarang:

```ini
[program:pddikti-backend]
command=/home/mahasiswa/YAFI-PROJ/api_pddikti_scrapping/venv/bin/uvicorn main:app --host 127.0.0.1 --port 8017 --workers 2
directory=/home/mahasiswa/YAFI-PROJ/api_pddikti_scrapping
user=root
autostart=true
autorestart=true
redirect_stderr=true
stdout_logfile=/var/log/pddikti/backend.log
stdout_logfile_maxbytes=10MB
stdout_logfile_backups=5
environment=PATH="/home/mahasiswa/YAFI-PROJ/api_pddikti_scrapping/venv/bin"
```

Lalu reload supervisor:

```bash
sudo supervisorctl reread
sudo supervisorctl update
sudo supervisorctl restart pddikti-backend
sudo supervisorctl status pddikti-backend
```

Kalau sukses, status harus `RUNNING`.

Kalau `BACKOFF` atau `FATAL`, cek log:

```bash
tail -50 /var/log/pddikti/backend.log
sudo supervisorctl tail -100 pddikti-backend
```

---

## 8. Pastikan backend benar-benar listening

Jangan percaya status `RUNNING` saja. Selalu cek port:

```bash
ss -tlnp | grep 8017
curl http://127.0.0.1:8017/api/health
```

Kalau tidak ada listener di `8017`, berarti worker backend sebenarnya gagal hidup.

---

## 9. Cek config Nginx

Edit file config:

```bash
sudo nano /etc/nginx/sites-available/pddikti-api
```

Isi yang direkomendasikan:

```nginx
server {
    listen 80;
    listen [::]:80;
    server_name api-pddikti-scrapping.widiyanto.web.id;

    location / {
        proxy_pass http://127.0.0.1:8017;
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

Pastikan symlink ke `sites-enabled` ada:

```bash
sudo ln -sf /etc/nginx/sites-available/pddikti-api /etc/nginx/sites-enabled/pddikti-api
```

Lalu cek dan reload:

```bash
sudo nginx -t
sudo systemctl reload nginx
sudo systemctl status nginx
```

Test local via Nginx:

```bash
curl http://127.0.0.1 -H "Host: api-pddikti-scrapping.widiyanto.web.id"
```

Kalau benar, response harus JSON dari FastAPI, bukan halaman `Welcome to nginx!`.

Kalau masih halaman default Nginx:

- cek symlink `sites-enabled`
- cek `server_name`
- cek `listen [::]:80`
- cek apakah `proxy_pass` sudah ke `127.0.0.1:8017`

---

## 10. Cek domain publik

Kalau backend dan Nginx sudah benar, test domain publik:

```bash
curl https://api-pddikti-scrapping.widiyanto.web.id/api/health
curl https://api-pddikti-scrapping.widiyanto.web.id/
```

Hasil yang diharapkan:

```json
{"status":"ok"}
```

dan root endpoint:

```json
{"message":"PDDikti Dosen Explorer API","version":"1.0.0","docs":"/docs"}
```

---

## 11. Kalau frontend lokal tidak bisa login

Kalau aplikasi Flutter web dijalankan dari `localhost`, tapi API ada di domain VPS, browser bisa menolak request kalau CORS belum diizinkan.

Gejalanya biasanya di UI muncul:

```text
Tidak dapat terhubung ke server
```

Padahal health endpoint publik sebenarnya hidup.

Solusi:

1. Tambahkan localhost ke `CORS_ORIGINS` di `.env`
2. Restart backend
3. Jalankan Flutter web di port tetap, misalnya:

```bash
flutter run -d chrome --web-port 3000
```

Contoh CORS:

```env
CORS_ORIGINS=https://pddikti-scrapping-web.vercel.app,http://localhost:3000,http://127.0.0.1:3000
```

---

## 12. Checklist update cepat

Kalau update rutin dan setup dasar sudah benar, urutannya cukup ini:

```bash
cd /home/mahasiswa/YAFI-PROJ/api_pddikti_scrapping
git pull origin main
source venv/bin/activate
pip install -r requirements.txt
sudo supervisorctl restart pddikti-backend
ss -tlnp | grep 8017
curl http://127.0.0.1:8017/api/health
sudo nginx -t
sudo systemctl reload nginx
curl https://api-pddikti-scrapping.widiyanto.web.id/api/health
```

Kalau semua aman, update backend selesai.

---

## Troubleshooting yang paling sering kejadian

### A. `Access denied for user ...`

Masalah ada di user/password database atau grant MySQL.

Yang dicek:

```bash
mysql -h 127.0.0.1 -P 3306 -u kneks_user -p pddikti_explorer -e "SELECT 1;"
```

Kalau ini gagal, perbaiki user MySQL dulu.

### B. `can't find command .../venv/bin/uvicorn`

Masalah ada di path supervisor.
Pastikan `command=` dan `directory=` mengarah ke path repo yang benar.

### C. `ValueError: password cannot be longer than 72 bytes`

Kalau `ADMIN_PASSWORD` sebenarnya normal tapi error tetap muncul saat hashing, biasanya bentrok `passlib` dan `bcrypt`.

Fix:

```bash
source venv/bin/activate
pip install --force-reinstall "bcrypt==4.0.1"
```

Lalu restart backend.

### D. Status supervisor `RUNNING` tapi port tidak listening

Jangan lihat status saja. Selalu cek:

```bash
ss -tlnp | grep 8017
curl http://127.0.0.1:8017/api/health
```

Kalau tidak listening, lihat log backend.

### E. `Welcome to nginx!`

Artinya request masih ditangkap server default Nginx, bukan config API kamu.

Yang dicek:

```bash
ls -la /etc/nginx/sites-enabled/ | grep pddikti
cat /etc/nginx/sites-available/pddikti-api
sudo nginx -t
```

Pastikan juga ada:

```nginx
listen 80;
listen [::]:80;
server_name api-pddikti-scrapping.widiyanto.web.id;
```

### F. Frontend muncul `Tidak dapat terhubung ke server`

Biasanya CORS, bukan backend mati total.

Tes dulu:

```bash
curl https://api-pddikti-scrapping.widiyanto.web.id/api/health
```

Kalau health hidup, tambahkan localhost ke `CORS_ORIGINS` lalu restart backend.

---

## Command penting yang sering dipakai

```bash
# Restart backend
sudo supervisorctl restart pddikti-backend

# Cek status backend
sudo supervisorctl status pddikti-backend

# Lihat log backend
tail -50 /var/log/pddikti/backend.log

# Cek port backend
ss -tlnp | grep 8017

# Test backend langsung
curl http://127.0.0.1:8017/api/health

# Test backend lewat Nginx
curl http://127.0.0.1 -H "Host: api-pddikti-scrapping.widiyanto.web.id"

# Reload Nginx
sudo nginx -t
sudo systemctl reload nginx

# Test domain publik
curl https://api-pddikti-scrapping.widiyanto.web.id/api/health
```

Simpan panduan ini sebagai acuan setiap kali backend diupdate lagi ke VPS.