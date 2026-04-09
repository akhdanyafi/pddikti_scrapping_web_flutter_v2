# PDDikti Dosen Explorer — Web Application

Webapp untuk scraping, menyimpan, dan menampilkan data dosen dari PDDikti API secara otomatis, dengan live progress monitoring dan multi-prodi filtering.

## Tech Stack

| Layer | Teknologi | Alasan |
|-------|-----------|--------|
| **Frontend** | Flutter Web | Sesuai keahlian user, cross-platform |
| **Backend** | Python FastAPI | Native async, WebSocket bawaan, bisa jalankan script scraping langsung |
| **Database** | MySQL (di VPS) | Sesuai permintaan user |
| **Realtime** | WebSocket | Live log streaming dari script ke Flutter |
| **Deployment** | VPS + Nginx + Supervisor | Standard production setup |

## Arsitektur

```
┌─────────────────────────────────────────────────────────────┐
│  FLUTTER WEB (Frontend)                                      │
│                                                              │
│  ┌──────────┐  ┌──────────────────┐  ┌────────────────────┐ │
│  │ Dashboard │  │ Scraping Manager │  │ Data Dosen Viewer  │ │
│  │ (stats)   │  │ (run + live log) │  │ (tabel + export)   │ │
│  └──────────┘  └──────────────────┘  └────────────────────┘ │
└──────────────────────────┬──────────────────────────────────┘
                           │ REST API + WebSocket
                           ▼
┌─────────────────────────────────────────────────────────────┐
│  VPS                                                         │
│                                                              │
│  ┌─────────────────────────────────────────────────────────┐ │
│  │  FastAPI Backend                                        │ │
│  │                                                         │ │
│  │  REST Endpoints:           WebSocket:                   │ │
│  │  ├ POST /api/scrape/start  ├ /ws/scrape/{job_id}        │ │
│  │  ├ GET  /api/scrape/jobs   │  (live log stream)         │ │
│  │  ├ GET  /api/dosen         │                            │ │
│  │  ├ GET  /api/dosen/{nidn}  Script Runner:               │ │
│  │  ├ GET  /api/prodi         ├ subprocess Python          │ │
│  │  ├ GET  /api/stats         ├ stdout → WebSocket         │ │
│  │  └ GET  /api/export/excel  └ INSERT ke MySQL on-the-fly │ │
│  └────────────────────────────┬────────────────────────────┘ │
│                               │                              │
│  ┌────────────────────────────▼────────────────────────────┐ │
│  │  MySQL Database                                         │ │
│  │                                                         │ │
│  │  ┌─────────┐ ┌──────────┐ ┌───────────┐ ┌───────────┐  │ │
│  │  │ dosen   │ │ prodi    │ │ pt        │ │ scrape_job│  │ │
│  │  └─────────┘ └──────────┘ └───────────┘ └───────────┘  │ │
│  └─────────────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────────────┘
```

---

## Database Schema (MySQL)

### Tabel: `perguruan_tinggi`

```sql
CREATE TABLE perguruan_tinggi (
    id          INT AUTO_INCREMENT PRIMARY KEY,
    pddikti_id  VARCHAR(255) UNIQUE,        -- ID dari API (base64)
    kode_pt     VARCHAR(20),
    nama        VARCHAR(255) NOT NULL,
    nama_singkat VARCHAR(50),
    alamat      TEXT,
    provinsi    VARCHAR(100),
    kab_kota    VARCHAR(100),
    website     VARCHAR(255),
    email       VARCHAR(255),
    status      VARCHAR(50),                -- Aktif / Tidak Aktif
    akreditasi  VARCHAR(50),
    created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    
    INDEX idx_nama (nama),
    INDEX idx_status (status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
```

### Tabel: `program_studi`

```sql
CREATE TABLE program_studi (
    id          INT AUTO_INCREMENT PRIMARY KEY,
    pddikti_id  VARCHAR(255) UNIQUE,
    pt_id       INT,
    nama        VARCHAR(255) NOT NULL,
    rumpun      VARCHAR(100),               -- 12 rumpun resmi Ekonomi Syariah
    jenjang     VARCHAR(10),                -- S1, S2, S3, D3, D4
    kode_prodi  VARCHAR(20),
    bidang_ilmu VARCHAR(100),
    status      VARCHAR(50),
    akreditasi  VARCHAR(50),
    created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    
    FOREIGN KEY (pt_id) REFERENCES perguruan_tinggi(id),
    INDEX idx_nama (nama),
    INDEX idx_rumpun (rumpun),
    INDEX idx_jenjang (jenjang)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
```

### Tabel: `dosen`

```sql
CREATE TABLE dosen (
    id                  INT AUTO_INCREMENT PRIMARY KEY,
    pddikti_id          VARCHAR(255) UNIQUE,
    nidn                VARCHAR(20) UNIQUE,
    nuptk               VARCHAR(30),
    nama                VARCHAR(255) NOT NULL,
    jenis_kelamin       VARCHAR(20),         -- Laki-laki / Perempuan
    jabatan_fungsional  VARCHAR(100),        -- Lektor, Profesor, dll
    pendidikan_terakhir VARCHAR(20),         -- S1, S2, S3
    status_ikatan_kerja VARCHAR(100),        -- Dosen Tetap, dll
    status_aktivitas    VARCHAR(50),         -- Aktif / Non-Aktif
    pt_id               INT,
    prodi_id            INT,
    rumpun_prodi        VARCHAR(100),        -- 12 rumpun resmi
    created_at          TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at          TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    
    FOREIGN KEY (pt_id) REFERENCES perguruan_tinggi(id),
    FOREIGN KEY (prodi_id) REFERENCES program_studi(id),
    INDEX idx_nama (nama),
    INDEX idx_nidn (nidn),
    INDEX idx_rumpun (rumpun_prodi),
    INDEX idx_jabatan (jabatan_fungsional),
    INDEX idx_jk (jenis_kelamin),
    INDEX idx_pendidikan (pendidikan_terakhir),
    INDEX idx_status (status_aktivitas)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
```

### Tabel: `scrape_job`

```sql
CREATE TABLE scrape_job (
    id              INT AUTO_INCREMENT PRIMARY KEY,
    status          ENUM('pending', 'running', 'completed', 'failed') DEFAULT 'pending',
    prodi_filter    JSON,                    -- ["EKONOMI SYARIAH", "PERBANKAN SYARIAH"]
    total_prodi     INT DEFAULT 0,
    resolved_prodi  INT DEFAULT 0,
    total_dosen     INT DEFAULT 0,
    new_dosen       INT DEFAULT 0,          -- Dosen baru (belum ada di DB)
    skipped_dosen   INT DEFAULT 0,          -- Dosen skip (sudah ada di DB)
    error_message   TEXT,
    started_at      TIMESTAMP NULL,
    completed_at    TIMESTAMP NULL,
    created_at      TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    
    INDEX idx_status (status),
    INDEX idx_created (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
```

### Tabel: `scrape_log`

```sql
CREATE TABLE scrape_log (
    id          INT AUTO_INCREMENT PRIMARY KEY,
    job_id      INT NOT NULL,
    level       ENUM('info', 'warning', 'error', 'success') DEFAULT 'info',
    message     TEXT NOT NULL,
    created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    
    FOREIGN KEY (job_id) REFERENCES scrape_job(id) ON DELETE CASCADE,
    INDEX idx_job (job_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
```

---

## Backend API Endpoints

### Scraping

| Method | Endpoint | Deskripsi |
|--------|----------|-----------|
| `POST` | `/api/scrape/start` | Mulai scraping job baru |
| `GET` | `/api/scrape/jobs` | Daftar semua scraping jobs |
| `GET` | `/api/scrape/jobs/{id}` | Detail satu job |
| `DELETE` | `/api/scrape/jobs/{id}` | Cancel/hapus job |
| `WS` | `/ws/scrape/{job_id}` | **WebSocket** — stream log realtime |

#### `POST /api/scrape/start`

```json
// Request
{
  "prodi_filter": ["EKONOMI SYARIAH", "PERBANKAN SYARIAH", "AKUNTANSI SYARIAH"],
  "semesters": ["20252", "20251", "20242"]  // opsional, default semua
}

// Response
{
  "job_id": 42,
  "status": "running",
  "message": "Scraping dimulai untuk 3 prodi"
}
```

#### `WS /ws/scrape/{job_id}`

```json
// Server → Client (streaming)
{"type": "log", "level": "info", "message": "Resolving prodi 1/3: EKONOMI SYARIAH..."}
{"type": "log", "level": "success", "message": "Found 258 prodi matches"}
{"type": "progress", "resolved": 50, "total": 258, "dosen_found": 412}
{"type": "log", "level": "info", "message": "Fetching homebase semester 20252..."}
{"type": "dosen_new", "count": 15, "prodi": "EKONOMI SYARIAH", "pt": "IAIN KENDARI"}
{"type": "progress", "resolved": 100, "total": 258, "dosen_found": 823}
{"type": "done", "total_dosen": 5244, "new": 3102, "skipped": 2142, "elapsed": "12m30s"}
```

---

### Data Dosen

| Method | Endpoint | Deskripsi |
|--------|----------|-----------|
| `GET` | `/api/dosen` | Daftar dosen (with pagination, filter, sort) |
| `GET` | `/api/dosen/{nidn}` | Detail satu dosen |
| `GET` | `/api/dosen/export` | Export ke Excel |

#### `GET /api/dosen`

```
Query params:
  ?page=1
  &per_page=50
  &search=ahmad                     (cari nama/nidn)
  &prodi=EKONOMI SYARIAH            (filter prodi, bisa multiple: prodi=A&prodi=B)
  &rumpun=PERBANKAN SYARIAH         (filter rumpun)
  &jabatan=Lektor                   (filter jabatan)
  &jenis_kelamin=Laki-laki
  &pendidikan=S3
  &status=Aktif
  &pt=IAIN KENDARI                  (filter PT)
  &sort_by=nama                     (nama, pt, jabatan, prodi)
  &sort_order=asc
```

```json
// Response
{
  "data": [
    {
      "id": 1,
      "nidn": "2008108802",
      "nama": "MULJIBIR RAHMAN",
      "jenis_kelamin": "Laki-laki",
      "jabatan_fungsional": "Lektor",
      "pendidikan_terakhir": "S3",
      "status_ikatan_kerja": "Dosen Tetap",
      "status_aktivitas": "Aktif",
      "perguruan_tinggi": "IAIN Kendari",
      "program_studi": "Perbankan Syariah",
      "rumpun_prodi": "PERBANKAN SYARIAH"
    }
  ],
  "pagination": {
    "page": 1,
    "per_page": 50,
    "total": 5244,
    "total_pages": 105
  },
  "filters_applied": {
    "prodi": ["EKONOMI SYARIAH"],
    "status": "Aktif"
  }
}
```

---

### Statistik & Referensi

| Method | Endpoint | Deskripsi |
|--------|----------|-----------|
| `GET` | `/api/stats` | Dashboard statistik |
| `GET` | `/api/prodi` | Daftar prodi di DB |
| `GET` | `/api/pt` | Daftar PT di DB |
| `GET` | `/api/rumpun` | Daftar 12 rumpun + jumlah dosen per rumpun |

#### `GET /api/stats`

```json
{
  "total_dosen": 5244,
  "total_prodi": 768,
  "total_pt": 312,
  "by_gender": { "Laki-laki": 2891, "Perempuan": 2353 },
  "by_jabatan": { "Lektor": 1200, "Asisten Ahli": 980, ... },
  "by_pendidikan": { "S2": 3500, "S3": 1200, "S1": 544 },
  "by_rumpun": {
    "EKONOMI SYARIAH / EKONOMI ISLAM": 1725,
    "PERBANKAN SYARIAH": 1024,
    ...
  },
  "last_scrape": "2026-03-31T10:00:00Z"
}
```

---

## Frontend Pages (Flutter Web)

### Page 1: Dashboard

```
┌──────────────────────────────────────────────────────────────┐
│  📊 PDDikti Dosen Explorer                        [Login]    │
├──────────────────────────────────────────────────────────────┤
│                                                              │
│  ┌──────────┐  ┌──────────┐  ┌──────────┐  ┌──────────────┐ │
│  │  5,244   │  │   768    │  │   312    │  │ Last Scrape  │ │
│  │  Dosen   │  │  Prodi   │  │    PT    │  │ 31 Mar 2026  │ │
│  └──────────┘  └──────────┘  └──────────┘  └──────────────┘ │
│                                                              │
│  ┌─────────────────────────┐  ┌────────────────────────────┐ │
│  │  Distribusi Per Rumpun  │  │  Distribusi Gender         │ │
│  │  (Bar Chart)            │  │  (Pie Chart)               │ │
│  │  ████████ Eksyar 1725   │  │     🔵 L 55.1%             │ │
│  │  ██████   Perbank 1024  │  │     🔴 P 44.9%             │ │
│  │  ████     HES 619       │  │                            │ │
│  └─────────────────────────┘  └────────────────────────────┘ │
│                                                              │
│  ┌─────────────────────────┐  ┌────────────────────────────┐ │
│  │  Jabatan Fungsional     │  │  Pendidikan Terakhir       │ │
│  │  (Donut Chart)          │  │  (Bar Chart)               │ │
│  └─────────────────────────┘  └────────────────────────────┘ │
└──────────────────────────────────────────────────────────────┘
```

### Page 2: Scraping Manager

```
┌──────────────────────────────────────────────────────────────┐
│  🔄 Scraping Manager                                         │
├──────────────────────────────────────────────────────────────┤
│                                                              │
│  Filter Prodi (pilih yang ingin di-scrape):                  │
│  ┌──────────────────────────────────────────────────────┐    │
│  │ [✓] EKONOMI SYARIAH  [✓] PERBANKAN SYARIAH           │    │
│  │ [ ] AKUNTANSI SYARIAH  [✓] HUKUM EKONOMI SYARIAH     │    │
│  │ [ ] KEUANGAN DAN PERBANKAN SYARIAH                   │    │
│  │ [ ] MANAJEMEN KEUANGAN SYARIAH   [ ] PARIWISATA      │    │
│  │ [ ] MANAJEMEN BISNIS SYARIAH     [ ] ASURANSI        │    │
│  │ [ ] MANAJEMEN HAJI DAN UMRAH     [ ] MAN. PERBANKAN  │    │
│  │ [ ] MANAJEMEN ZAKAT DAN WAKAF                        │    │
│  └──────────────────────────────────────────────────────┘    │
│                                                              │
│  Semester: [✓] 20252  [✓] 20251  [✓] 20242  [ ] 20241       │
│                                                              │
│  [ 🚀 Mulai Scraping ]                                      │
│                                                              │
│  ┌──── Live Progress ────────────────────────────────────┐   │
│  │ ████████████░░░░░░░░  60% (461/768 prodi)             │   │
│  │                                                       │   │
│  │ [10:15:01] ✅ Resolving: EKONOMI SYARIAH IAIN KENDARI │   │
│  │ [10:15:02] 📊 Found 15 dosen, 12 baru, 3 skip        │   │
│  │ [10:15:03] ✅ Resolving: PERBANKAN SYARIAH IAIN LANGA │   │
│  │ [10:15:04] 📊 Found 7 dosen, 5 baru, 2 skip          │   │
│  │ [10:15:05] 🔄 Fetching semester 20251...              │   │
│  │ [10:15:06] 📊 Total unik: 3,421 (+5 baru)            │   │
│  └───────────────────────────────────────────────────────┘   │
│                                                              │
│  ┌──── Riwayat Job ──────────────────────────────────────┐   │
│  │ #42  ✅ Completed  3 prodi   5244 dosen  12m   hari ini│   │
│  │ #41  ✅ Completed  12 prodi  4891 dosen  45m   kemarin │   │
│  │ #40  ❌ Failed     error: timeout        2m   2 hari   │   │
│  └───────────────────────────────────────────────────────┘   │
└──────────────────────────────────────────────────────────────┘
```

### Page 3: Data Dosen

```
┌──────────────────────────────────────────────────────────────┐
│  👨‍🏫 Data Dosen                          [ 📥 Export Excel ] │
├──────────────────────────────────────────────────────────────┤
│                                                              │
│  Pencarian: [________________🔍]                             │
│                                                              │
│  Filter:                                                     │
│  Rumpun: [Semua ▾]  Jabatan: [Semua ▾]  Gender: [Semua ▾]   │
│  PT:     [Semua ▾]  Pendidikan: [Semua ▾]  Status: [Aktif▾] │
│                                                              │
│  Menampilkan 1-50 dari 5.244 dosen                           │
│  ┌────┬───────────────┬──────────────┬─────────┬──────────┐  │
│  │ No │ Nama          │ PT           │ Prodi   │ Jabatan  │  │
│  ├────┼───────────────┼──────────────┼─────────┼──────────┤  │
│  │ 1  │ MULJIBIR R.   │ IAIN Kendari │ Perbank │ Lektor   │  │
│  │ 2  │ AHMAD S.      │ UIN Surabaya │ Eksyar  │ Prof     │  │
│  │ 3  │ SITI N.       │ IAIN Langsa  │ HES     │ As. Ahli │  │
│  │ .. │ ...           │ ...          │ ...     │ ...      │  │
│  └────┴───────────────┴──────────────┴─────────┴──────────┘  │
│                                                              │
│  [◀ Prev]  Halaman 1 dari 105  [Next ▶]                     │
└──────────────────────────────────────────────────────────────┘
```

---

## Proposed Changes

### Backend (Python FastAPI)

#### [NEW] `backend/main.py`
Entry point FastAPI. CORS middleware, router mounting.

#### [NEW] `backend/database.py`
MySQL connection pool menggunakan `aiomysql` + `SQLAlchemy` async.

#### [NEW] `backend/models.py`
SQLAlchemy ORM models: `Dosen`, `ProgramStudi`, `PerguruanTinggi`, `ScrapeJob`, `ScrapeLog`.

#### [NEW] `backend/routers/dosen.py`
REST endpoints untuk CRUD dosen: list (paginated + filtered), detail, export Excel.

#### [NEW] `backend/routers/scrape.py`
REST + WebSocket endpoints untuk scraping: start job, list jobs, cancel, dan `/ws/scrape/{job_id}` untuk live log streaming.

#### [NEW] `backend/routers/stats.py`
Dashboard statistik: total dosen/prodi/PT, distribusi per rumpun/gender/jabatan/pendidikan.

#### [NEW] `backend/services/scraper.py`
Core scraping engine (refaktor dari `pddikti_dosen_ekosyariah.py`):
- Resolve prodi dari PDDikti API
- Fetch dosen homebase (union semua semester)
- **Dedup ke MySQL** — `INSERT IGNORE` atau `ON DUPLICATE KEY UPDATE`
- Setiap langkah: kirim log ke WebSocket + simpan ke `scrape_log`

#### [NEW] `backend/services/exporter.py`
Export data dosen dari MySQL ke Excel (openpyxl), dengan filter yang sama seperti API.

#### [NEW] `backend/requirements.txt`
```
fastapi
uvicorn[standard]
aiomysql
sqlalchemy[asyncio]
openpyxl
requests
python-multipart
```

---

### Frontend (Flutter Web)

#### [NEW] `frontend/lib/main.dart`
Flutter app entry point, routing, theme.

#### [NEW] `frontend/lib/services/api_service.dart`
HTTP client untuk berkomunikasi dengan backend FastAPI.

#### [NEW] `frontend/lib/services/websocket_service.dart`
WebSocket client untuk menerima live log dari scraping job.

#### [NEW] `frontend/lib/models/dosen.dart`
Data model: `Dosen`, `ProgramStudi`, `ScrapeJob`.

#### [NEW] `frontend/lib/pages/dashboard_page.dart`
Halaman utama: statistik, chart distribusi.

#### [NEW] `frontend/lib/pages/scraping_page.dart`
Halaman scraping: pilih prodi, jalankan, live progress bar + log viewer.

#### [NEW] `frontend/lib/pages/dosen_page.dart`
Halaman tabel dosen: search, multi-filter, pagination, export Excel.

#### [NEW] `frontend/lib/widgets/`
Reusable widgets: `StatCard`, `ProdiChipSelector`, `LiveLogViewer`, `DosenTable`, `FilterBar`.

---

## Alur Scraping (Detail)

```
1. User pilih prodi di Flutter → klik "Mulai Scraping"
         ↓
2. Flutter POST /api/scrape/start { prodi_filter: [...] }
         ↓
3. Backend buat record di tabel `scrape_job` (status: running)
         ↓
4. Backend spawn background task (asyncio) menjalankan scraper
         ↓
5. Flutter connect ke WS /ws/scrape/{job_id}
         ↓
6. Scraper mulai:
   a. Load prodi_target_list.json, filter sesuai prodi_filter
   b. Untuk setiap prodi:
      - Resolve ID via /pencarian/prodi/{keyword}  
      - Untuk setiap semester:
        - GET /dosen/homebase/{prodi_id}?semester={sem}
        - Untuk setiap dosen:
          - CEK MySQL: SELECT COUNT(*) FROM dosen WHERE nidn = ?
          - Kalau SUDAH ADA → skip (kirim log "skip")
          - Kalau BELUM ADA → INSERT + kirim log "new"
      - Kirim progress via WebSocket
         ↓
7. Selesai → update scrape_job (status: completed)
         ↓
8. Flutter terima "done" via WS → refresh tabel dosen dari /api/dosen
```

---

## Deployment (VPS)

### Struktur di VPS

```
/var/www/pddikti-explorer/
├── backend/
│   ├── main.py
│   ├── database.py
│   ├── models.py
│   ├── routers/
│   ├── services/
│   ├── data/
│   │   └── prodi_target_list.json
│   ├── requirements.txt
│   └── .env
├── frontend/
│   └── build/web/        ← hasil flutter build web
└── nginx/
    └── pddikti.conf
```

### Nginx Config

```nginx
server {
    listen 80;
    server_name pddikti.yourdomain.com;

    # Frontend (Flutter Web)
    location / {
        root /var/www/pddikti-explorer/frontend/build/web;
        try_files $uri $uri/ /index.html;
    }

    # Backend API
    location /api/ {
        proxy_pass http://127.0.0.1:8000;
        proxy_set_header Host $host;
    }

    # WebSocket
    location /ws/ {
        proxy_pass http://127.0.0.1:8000;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_read_timeout 3600s;
    }
}
```

### Supervisor Config (backend)

```ini
[program:pddikti-backend]
command=/var/www/pddikti-explorer/backend/venv/bin/uvicorn main:app --host 0.0.0.0 --port 8000
directory=/var/www/pddikti-explorer/backend
autostart=true
autorestart=true
stderr_logfile=/var/log/pddikti-backend.err.log
stdout_logfile=/var/log/pddikti-backend.out.log
```

---

## Prioritas Implementasi

### Phase 1: Backend Core (hari 1-2)
- [ ] Setup FastAPI project + MySQL connection
- [ ] Database migration (create tables)
- [ ] Scraper service (refaktor dari script Python)
- [ ] `POST /api/scrape/start` + WebSocket progress
- [ ] `GET /api/dosen` (paginated + filtered)
- [ ] `GET /api/stats`

### Phase 2: Flutter Frontend (hari 3-4)
- [ ] Setup Flutter Web project
- [ ] API service + WebSocket service
- [ ] Dashboard page (stats + charts)
- [ ] Scraping page (prodi selector + live log)
- [ ] Dosen page (tabel + filter + pagination)

### Phase 3: Polish & Deploy (hari 5)
- [ ] Export Excel dari webapp
- [ ] Error handling & edge cases
- [ ] Deploy ke VPS (Nginx + Supervisor)
- [ ] Testing end-to-end

---

## Open Questions

> [!IMPORTANT]
> 1. **Domain/subdomain:** Apakah sudah punya domain untuk webapp ini? (misal `pddikti.yourdomain.com`)
> 2. **Auth:** Perlu login/autentikasi untuk akses webapp, atau public?
> 3. **VPS specs:** OS apa? RAM & CPU berapa? (untuk estimasi concurrent scraping)
> 4. **MySQL:** Sudah terinstall di VPS? Atau perlu setup dari awal?
> 5. **Scope awal:** Mau mulai dari backend dulu (bisa di-test via Postman), atau frontend + backend bareng?
