# Dokumentasi Backend — PDDikti Dosen Explorer

> Dokumen ini menjelaskan **seluruh isi folder backend** secara detail dan baris per baris,
> dengan bahasa yang mudah dipahami. Cocok untuk referensi developer maupun siapa saja
> yang ingin memahami cara kerja API ini dari dalam.

---

## 📁 Struktur Folder Backend

```
backend/
└── api_pddikti_scrapping/
    ├── main.py              ← Titik masuk utama aplikasi FastAPI
    ├── config.py            ← Konfigurasi & pengaturan aplikasi
    ├── database.py          ← Koneksi ke database MySQL
    ├── models.py            ← Definisi tabel-tabel database
    ├── auth.py              ← Logika login, JWT, dan proteksi endpoint
    ├── migrate.py           ← Script migrasi kolom database manual
    ├── requirements.txt     ← Daftar library Python yang dibutuhkan
    ├── routers/
    │   ├── auth_router.py   ← Endpoint login, logout, session
    │   ├── admin_router.py  ← Endpoint kelola user (khusus admin)
    │   ├── dosen_router.py  ← Endpoint data dosen, filter, ekspor
    │   ├── scrape_router.py ← Endpoint kontrol proses scraping
    │   └── stats_router.py  ← Endpoint statistik untuk dashboard
    └── services/
        ├── scraper.py       ← Mesin utama scraping data dari PDDikti
        └── exporter.py      ← Generator file Excel untuk ekspor data
```

---

## ⚙️ `requirements.txt` — Library yang Digunakan

File ini mendaftarkan semua library Python yang harus diinstal agar backend bisa berjalan.

```
fastapi==0.115.0          ← Framework web utama untuk membangun API
uvicorn[standard]==0.30.0 ← Server HTTP yang menjalankan FastAPI
aiomysql==0.2.0           ← Driver MySQL yang mendukung async (non-blocking)
sqlalchemy[asyncio]==2.0.35 ← ORM untuk query database secara async
openpyxl==3.1.5           ← Library untuk membuat/menulis file Excel (.xlsx)
requests==2.32.3          ← Library HTTP untuk memanggil API PDDikti eksternal
python-multipart==0.0.9   ← Untuk menerima form data di endpoint FastAPI
python-jose[cryptography]==3.3.0 ← Library untuk encode/decode token JWT
passlib[bcrypt]==1.7.4    ← Library untuk hash dan verifikasi password
bcrypt==4.0.1             ← Algoritma hashing password yang sangat aman
pydantic-settings==2.5.2  ← Untuk membaca konfigurasi dari file .env
python-dotenv==1.0.1      ← Untuk memuat file .env ke environment variable
```

**Cara install semua sekaligus:**
```bash
pip install -r requirements.txt
```

---

## 🔧 `config.py` — Konfigurasi Aplikasi

File ini adalah "pusat pengaturan" aplikasi. Semua nilai seperti password database, secret key JWT,
dan pengaturan CORS dibaca dari sini.

```python
class Settings(BaseSettings):
```
- Kelas ini mewarisi `BaseSettings` dari `pydantic-settings`.
- Artinya semua atribut di bawah ini **bisa di-override** lewat file `.env` atau environment variable di server.
- Jika tidak ada `.env`, maka nilai default yang dipakai.

```python
    DB_HOST: str = "localhost"
    DB_PORT: int = 3306
    DB_USER: str = "pddikti_user"
    DB_PASSWORD: str = "password"
    DB_NAME: str = "pddikti_explorer"
```
- Ini adalah konfigurasi koneksi ke database MySQL.
- `DB_HOST` = alamat server database (default: `localhost` = di komputer yang sama).
- `DB_PORT` = port MySQL (default standar: `3306`).
- Di production (VPS), nilai ini diisi lewat file `.env`.

```python
    JWT_SECRET: str = "change-this-to-a-very-long-random-string"
    JWT_ALGORITHM: str = "HS256"
    JWT_EXPIRE_MINUTES: int = 480
```
- `JWT_SECRET` = kunci rahasia untuk menandatangani token login. **Wajib diganti** di production.
- `JWT_ALGORITHM` = metode enkripsi token, `HS256` adalah standar yang umum dipakai.
- `JWT_EXPIRE_MINUTES` = token login berlaku **480 menit = 8 jam** setelah dibuat.

```python
    INACTIVITY_TIMEOUT: int = 1800
```
- Jika user tidak melakukan apa-apa selama **1800 detik = 30 menit**, sesi otomatis berakhir.

```python
    ADMIN_USERNAME: str = "admin"
    ADMIN_PASSWORD: str = "admin123"
```
- Akun admin default yang dibuat otomatis pertama kali aplikasi jalan.
- Di production wajib diganti lewat `.env`.

```python
    CORS_ORIGINS: str = "*"
```
- CORS = aturan browser soal "domain mana saja yang boleh memanggil API ini".
- `"*"` = semua domain boleh. Untuk production bisa diisi spesifik, contoh: `https://app.vercel.app`.

```python
    @property
    def DATABASE_URL(self) -> str:
        return f"mysql+aiomysql://{self.DB_USER}:{self.DB_PASSWORD}@{self.DB_HOST}:{self.DB_PORT}/{self.DB_NAME}"
```
- Ini adalah properti yang otomatis **merakit URL koneksi database** dari komponen-komponen di atas.
- Format: `mysql+aiomysql://user:password@host:port/nama_database`.
- `aiomysql` di depan = driver async untuk MySQL.

```python
@lru_cache()
def get_settings() -> Settings:
    return Settings()
```
- Fungsi ini mengembalikan satu instance `Settings` yang di-cache.
- `@lru_cache()` = hanya dibuat **sekali saja** selama aplikasi hidup, tidak dibuat ulang setiap request.
- Ini efisien karena membaca file `.env` cukup sekali.

---

## 🗄️ `database.py` — Koneksi Database

File ini mengatur **bagaimana aplikasi terhubung ke MySQL** dan menyediakan sesi database untuk setiap request.

```python
engine = create_async_engine(
    settings.DATABASE_URL,
    echo=False,
    pool_size=10,
    max_overflow=20,
    pool_pre_ping=True,
    pool_recycle=3600,
)
```
- `engine` = mesin utama koneksi database. Ibarat "konektor" antara Python dan MySQL.
- `echo=False` = tidak menampilkan query SQL di terminal (aktifkan jadi `True` untuk debug).
- `pool_size=10` = maksimal 10 koneksi database yang dijaga tetap terbuka (connection pool).
- `max_overflow=20` = jika pool penuh, boleh tambah 20 koneksi lagi sementara.
- `pool_pre_ping=True` = setiap koneksi dicek dulu sebelum dipakai, supaya tidak error jika MySQL sempat restart.
- `pool_recycle=3600` = koneksi yang sudah berusia 1 jam (3600 detik) akan diperbarui, mencegah koneksi "mati".

```python
AsyncSessionLocal = async_sessionmaker(
    engine,
    class_=AsyncSession,
    expire_on_commit=False,
)
```
- Ini adalah "pabrik sesi". Setiap kali perlu berinteraksi dengan database, kita minta sesi baru dari sini.
- `expire_on_commit=False` = setelah `commit()`, data objek tidak "kadaluarsa" dan masih bisa dibaca.

```python
class Base(DeclarativeBase):
    pass
```
- Kelas dasar yang diwarisi oleh semua model database (tabel).
- SQLAlchemy butuh ini untuk tahu tabel mana saja yang perlu dikelola.

```python
async def get_db():
    async with AsyncSessionLocal() as session:
        try:
            yield session
        finally:
            await session.close()
```
- Fungsi ini adalah **dependency** yang disuntikkan ke setiap endpoint yang butuh database.
- `yield session` = memberikan sesi ke endpoint, lalu setelah selesai, baris `finally` menutup sesi.
- Ini memastikan **koneksi tidak bocor** (selalu ditutup walaupun ada error).

```python
async def _sync_columns(conn):
```
- Fungsi internal yang berjalan saat startup.
- Cara kerjanya: **membandingkan** kolom yang ada di kode (`models.py`) dengan kolom yang benar-benar ada di tabel MySQL.
- Jika ada kolom baru di kode yang belum ada di tabel → otomatis jalankan `ALTER TABLE ... ADD COLUMN`.
- Ini adalah **auto-migrasi sederhana** tanpa perlu tools seperti Alembic.

```python
async def init_db():
    async with engine.begin() as conn:
        await conn.run_sync(_sync_columns)
        await conn.run_sync(Base.metadata.create_all)
```
- Dipanggil saat aplikasi pertama kali startup.
- `_sync_columns` = tambah kolom yang kurang.
- `Base.metadata.create_all` = buat tabel baru jika belum ada.

---

## 📋 `models.py` — Definisi Tabel Database

File ini mendefinisikan **struktur semua tabel** di database menggunakan SQLAlchemy ORM.
Setiap kelas = satu tabel di MySQL.

---

### Tabel `users` — Akun Pengguna

```python
class User(Base):
    __tablename__ = "users"
    id = Column(Integer, primary_key=True, autoincrement=True)
```
- `id` = nomor urut otomatis. Setiap user punya ID unik.

```python
    username = Column(String(100), unique=True, nullable=False)
    password_hash = Column(String(255), nullable=False)
    display_name = Column(String(255), nullable=False)
```
- `username` = nama login, harus unik (tidak boleh duplikat).
- `password_hash` = password yang sudah di-hash dengan bcrypt. **Tidak pernah disimpan dalam bentuk plain text.**
- `display_name` = nama tampilan (contoh: "Achmad Yafi").

```python
    role = Column(Enum("admin", "user"), default="user", nullable=False)
    is_active = Column(Boolean, default=True, nullable=False)
    is_online = Column(Boolean, default=False, nullable=False)
```
- `role` = hanya bisa berisi `"admin"` atau `"user"`. Admin punya akses lebih luas.
- `is_active` = jika `False`, user tidak bisa login.
- `is_online` = menandai apakah user sedang aktif/login.

```python
    last_activity = Column(TIMESTAMP, nullable=True)
    last_login = Column(TIMESTAMP, nullable=True)
    last_logout = Column(TIMESTAMP, nullable=True)
```
- Waktu terakhir user aktif, login, dan logout — dipakai untuk deteksi inaktivitas.

```python
    activities = relationship("UserActivity", back_populates="user", cascade="all, delete-orphan")
    sessions = relationship("UserSession", back_populates="user", cascade="all, delete-orphan")
```
- `relationship` = menghubungkan tabel. Jika user dihapus (`cascade="all, delete-orphan"`), semua aktivitas dan sesinya ikut terhapus otomatis.

---

### Tabel `user_sessions` — Sesi Login Aktif

```python
class UserSession(Base):
    __tablename__ = "user_sessions"
    token = Column(String(500), nullable=False)
    is_active = Column(Boolean, default=True, nullable=False)
    last_activity = Column(TIMESTAMP, server_default=func.now())
```
- Setiap kali user login, token JWT-nya disimpan di sini.
- `is_active` = `False` berarti sesi sudah berakhir (logout atau expired).
- `last_activity` = diupdate setiap kali user melakukan sesuatu (request, heartbeat).
- Sistem ini memastikan **hanya satu sesi aktif per user** — jika login lagi dari browser lain, sesi lama dimatikan.

---

### Tabel `user_activities` — Log Aktivitas User

```python
class UserActivity(Base):
    __tablename__ = "user_activities"
    action = Column(String(100), nullable=False)
    detail = Column(Text, nullable=True)
    ip_address = Column(String(45), nullable=True)
```
- Mencatat semua tindakan penting: login, logout, mulai scraping, ekspor data, dll.
- `ip_address` = IP user dicatat untuk audit keamanan.
- Hanya admin yang bisa melihat log ini.

---

### Tabel `perguruan_tinggi` — Data Kampus

```python
class PerguruanTinggi(Base):
    __tablename__ = "perguruan_tinggi"
    pddikti_id = Column(String(255), unique=True, nullable=True)
    kode_pt = Column(String(20), nullable=True)
    nama = Column(String(255), nullable=False)
    provinsi = Column(String(100), nullable=True)
    status = Column(String(50), nullable=True)
    akreditasi = Column(String(50), nullable=True)
```
- Menyimpan data kampus/universitas yang ditemukan saat scraping.
- `pddikti_id` = ID unik kampus di sistem PDDikti.
- `akreditasi` = status akreditasi kampus (A, B, C, Unggul, dll).

```python
    kelompok = Column(String(50), nullable=True)   # contoh: PTKIN / NON PTKIN
    pembina = Column(String(50), nullable=True)    # contoh: DIKTI / DIKTIS
    status_pt = Column(String(50), nullable=True)  # contoh: PTN / PTS
```
- Tiga kolom tambahan ini ditambahkan belakangan (via `migrate.py`).
- `kelompok` = apakah termasuk Perguruan Tinggi Keagamaan Islam Negeri atau bukan.
- `pembina` = kementerian pembinanya (Dikti atau Diktis/Kemenag).
- `status_pt` = negeri atau swasta.

```python
    program_studi = relationship("ProgramStudi", back_populates="pt")
    prodi_details = relationship("ProdiDetail", back_populates="pt")
    dosen = relationship("Dosen", back_populates="pt")
```
- Satu kampus bisa punya banyak program studi, prodi detail, dan dosen.

---

### Tabel `program_studi` — Program Studi

```python
class ProgramStudi(Base):
    __tablename__ = "program_studi"
    pddikti_id = Column(String(255), unique=True, nullable=True)
    pt_id = Column(Integer, ForeignKey("perguruan_tinggi.id"), nullable=True)
    nama = Column(String(255), nullable=False)
    rumpun = Column(String(100), nullable=True)
    jenjang = Column(String(10), nullable=True)
```
- Menyimpan data program studi per kampus.
- `pt_id` = foreign key ke tabel `perguruan_tinggi` — artinya prodi ini **milik** kampus tertentu.
- `rumpun` = kategori rumpun prodi (contoh: "EKONOMI SYARIAH").
- `jenjang` = S1, S2, D3, dll.

---

### Tabel `dosen` — Data Dosen

```python
class Dosen(Base):
    __tablename__ = "dosen"
    nidn = Column(String(20), unique=True, nullable=True)
    nuptk = Column(String(30), nullable=True)
    nama = Column(String(255), nullable=False)
    jenis_kelamin = Column(String(20), nullable=True)
    jabatan_fungsional = Column(String(100), nullable=True)
    pendidikan_terakhir = Column(String(20), nullable=True)
    status_ikatan_kerja = Column(String(100), nullable=True)
    status_aktivitas = Column(String(50), nullable=True)
    pt_id = Column(Integer, ForeignKey("perguruan_tinggi.id"), nullable=True)
    prodi_id = Column(Integer, ForeignKey("program_studi.id"), nullable=True)
    rumpun_prodi = Column(String(100), nullable=True)
```
- Ini adalah tabel **paling inti** — menyimpan semua data dosen hasil scraping.
- `nidn` = Nomor Induk Dosen Nasional. Bersifat unik, tidak boleh ada duplikat.
- `jabatan_fungsional` = Tenaga Pengajar, Asisten Ahli, Lektor, Lektor Kepala, Guru Besar.
- `pendidikan_terakhir` = S1, S2, S3, dll.
- `pt_id` & `prodi_id` = relasi ke kampus dan prodi tempat dosen tersebut mengajar.

```python
    __table_args__ = (
        Index("idx_dosen_nama", "nama"),
        Index("idx_dosen_nidn", "nidn"),
        ...
    )
```
- Index database dibuat di kolom-kolom yang sering dipakai untuk filter dan pencarian.
- Ini mempercepat query secara signifikan ketika data sudah ribuan/puluhan ribu baris.

---

### Tabel `prodi_detail` — Detail Prodi Nasional

```python
class ProdiDetail(Base):
    __tablename__ = "prodi_detail"
    nama_prodi = Column(String(255), nullable=False)
    rumpun = Column(String(100), nullable=True)
    jumlah_dosen = Column(Integer, default=0)
    akreditasi = Column(String(100), nullable=True)
    ptn_pts = Column(String(10), nullable=True)
    ptkin_non_ptkin = Column(String(20), nullable=True)
    dikti_diktis = Column(String(20), nullable=True)
    provinsi = Column(String(100), nullable=True)
    semester_terakhir = Column(String(10), nullable=True)
```
- Menyimpan **satu baris per prodi** dari seluruh kampus di Indonesia, lengkap dengan klasifikasi.
- Diisi pada STEP 2 proses scraping.
- Kolom `semester_terakhir` = semester terakhir yang ada data dosennya (contoh: `20251`).

---

### Tabel `scrape_job` — Riwayat Pekerjaan Scraping

```python
class ScrapeJob(Base):
    __tablename__ = "scrape_job"
    status = Column(Enum("pending", "running", "completed", "failed", "cancelled"), default="pending")
    prodi_filter = Column(JSON, nullable=True)
    total_prodi = Column(Integer, default=0)
    resolved_prodi = Column(Integer, default=0)
    total_dosen = Column(Integer, default=0)
    new_dosen = Column(Integer, default=0)
    skipped_dosen = Column(Integer, default=0)
    started_at = Column(TIMESTAMP, nullable=True)
    completed_at = Column(TIMESTAMP, nullable=True)
```
- Setiap kali user menekan tombol "Mulai Scraping", satu baris baru dibuat di tabel ini.
- `status` hanya bisa salah satu dari 5 nilai tersebut.
- `prodi_filter` = disimpan dalam format JSON, berisi daftar rumpun prodi yang dipilih user.
- `total_dosen` vs `new_dosen` vs `skipped_dosen` = statistik hasil scraping.

---

### Tabel `scrape_log` — Log Baris per Baris Scraping

```python
class ScrapeLog(Base):
    __tablename__ = "scrape_log"
    job_id = Column(Integer, ForeignKey("scrape_job.id", ondelete="CASCADE"), nullable=False)
    level = Column(Enum("info", "warning", "error", "success"), default="info")
    message = Column(Text, nullable=False)
```
- Setiap pesan log yang muncul di layar saat scraping berjalan → disimpan ke sini.
- `level` = warna/tipe pesan: info (biru), warning (kuning), error (merah), success (hijau).
- `ondelete="CASCADE"` = jika job dihapus, semua log-nya ikut terhapus.

---

## 🔐 `auth.py` — Autentikasi & Autorisasi

File ini adalah "penjaga pintu" — mengatur **siapa yang boleh akses apa**.

### Fungsi `hash_password` & `verify_password`

```python
pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")

def hash_password(password: str) -> str:
    return pwd_context.hash(password)

def verify_password(plain: str, hashed: str) -> bool:
    return pwd_context.verify(plain, hashed)
```
- `hash_password` = mengubah password biasa menjadi string acak yang tidak bisa dibaca (contoh: `$2b$12$xD7...`).
- `verify_password` = mengecek apakah password yang dimasukkan user cocok dengan hash yang tersimpan.
- **Tidak pernah ada fungsi "unhash"** — bcrypt satu arah. Inilah mengapa password aman walaupun database bocor.

### Fungsi `create_access_token`

```python
def create_access_token(data: dict, expires_delta: Optional[timedelta] = None) -> str:
    to_encode = data.copy()
    expire = datetime.now(timezone.utc) + (expires_delta or timedelta(minutes=settings.JWT_EXPIRE_MINUTES))
    to_encode.update({"exp": expire})
    return jwt.encode(to_encode, settings.JWT_SECRET, algorithm=settings.JWT_ALGORITHM)
```
- Membuat token JWT (JSON Web Token).
- Token berisi `data` (biasanya `user_id` dan `role`) yang ditandatangani dengan `JWT_SECRET`.
- Token tidak bisa dipalsukan tanpa tahu `JWT_SECRET`.
- Token otomatis expired setelah 8 jam.

### Fungsi `get_current_user` (Dependency Utama)

```python
async def get_current_user(credentials, db) -> User:
```
- Ini adalah fungsi yang **dijalankan otomatis setiap request** ke endpoint yang butuh login.
- Alur kerjanya:
  1. Ambil token dari header `Authorization: Bearer <token>`.
  2. Decode token → ambil `user_id`.
  3. Cek apakah ada sesi aktif dengan token itu di tabel `user_sessions`.
  4. Cek apakah sudah lebih dari 30 menit tidak ada aktivitas → auto-logout.
  5. Update waktu `last_activity` di sesi.
  6. Kembalikan objek `User`.
- Jika salah satu langkah gagal → lempar error `401 Unauthorized`.

### Fungsi `get_current_user_for_download`

```python
async def get_current_user_for_download(request, token_param, credentials, db) -> User:
```
- Versi khusus dari `get_current_user` untuk endpoint **download file Excel**.
- Browser saat download file tidak bisa kirim header Authorization → token dikirim lewat URL: `?token=xxx`.
- Fungsi ini menerima token dari **dua sumber**: header Auth ATAU query param `?token=`.

### Fungsi `check_single_user_lock`

```python
async def check_single_user_lock(db, exclude_user_id=None) -> Optional[User]:
```
- Implementasi sistem **single-user lock**: hanya satu user non-admin yang boleh aktif di satu waktu.
- Caranya: cek semua sesi yang aktif. Jika ada user lain yang sedang aktif, kembalikan user itu.
- Jika ada job scraping yang sedang berjalan, user yang menjalankan scraping dianggap "mengunci sistem" walaupun sudah logout dari browser.
- Admin **selalu bisa bypass** lock ini.

### Fungsi `get_admin_user`

```python
async def get_admin_user(user: User = Depends(get_current_user)) -> User:
    if user.role != "admin":
        raise HTTPException(status_code=403, detail="Akses khusus admin")
    return user
```
- Wrapper di atas `get_current_user`. Jika user bukan admin → langsung tolak dengan error 403.
- Digunakan di semua endpoint admin.

### Fungsi `create_default_admin`

```python
async def create_default_admin(db):
```
- Dipanggil saat startup di `main.py`.
- Cek apakah sudah ada user dengan username `admin`. Jika belum → buat akun admin default.
- Nilai default diambil dari `config.py` (`ADMIN_USERNAME` dan `ADMIN_PASSWORD`).

---

## 🚀 `main.py` — Titik Masuk Utama Aplikasi

File ini adalah "jantung" aplikasi — tempat FastAPI dikonfigurasi dan semua bagian digabungkan.

### Import Router

```python
from routers.auth_router import router as auth_router
from routers.admin_router import router as admin_router
from routers.dosen_router import router as dosen_router
from routers.scrape_router import router as scrape_router
from routers.stats_router import router as stats_router
```
- Setiap file router diimport dan diberi alias.
- Router = sekumpulan endpoint yang dikelompokkan berdasarkan fungsinya.

### Background Tasks (Auto-Logout)

```python
async def session_cleanup_task():
    while True:
        await asyncio.sleep(60)  # Jalan setiap 1 menit
        # Cek semua sesi aktif
        # Jika inaktif > 30 menit → matikan sesi
```
- Task ini berjalan terus di belakang (background) selama aplikasi hidup.
- Setiap **1 menit** mengecek semua sesi aktif.
- Sesi yang tidak ada aktivitas > 30 menit → otomatis dimatikan dan user ditandai offline.

```python
async def scraping_activity_checker():
    while True:
        await asyncio.sleep(120)  # Jalan setiap 2 menit
        # Jika ada job scraping yang running...
        # ...perpanjang semua sesi aktif agar tidak ter-logout
```
- Task kedua: menjaga sesi user tidak expired **selama proses scraping berjalan**.
- Ini penting karena scraping bisa berjalan lama (berjam-jam), tapi kita tidak mau user ter-logout di tengah jalan.

### Lifespan (Startup & Shutdown)

```python
@asynccontextmanager
async def lifespan(app: FastAPI):
    # === STARTUP ===
    await init_db()               # Buat/update tabel database
    await create_default_admin()  # Pastikan akun admin ada
    cleanup_task = asyncio.create_task(session_cleanup_task())    # Mulai background task 1
    activity_task = asyncio.create_task(scraping_activity_checker()) # Mulai background task 2

    yield  # Aplikasi berjalan di sini

    # === SHUTDOWN ===
    cleanup_task.cancel()   # Hentikan background task saat server mati
    activity_task.cancel()
```
- Kode sebelum `yield` jalan saat **server pertama kali dinyalakan**.
- Kode setelah `yield` jalan saat **server dimatikan**.

### CORS Middleware

```python
cors_origins = ["*"] if settings.CORS_ORIGINS == "*" else [...]
app.add_middleware(CORSMiddleware, allow_origins=cors_origins, ...)
```
- CORS = mekanisme keamanan browser yang memblokir request lintas domain.
- Middleware ini **mengizinkan** domain tertentu (atau semua domain jika `*`) untuk memanggil API.
- `allow_credentials` diset `False` jika origins = `"*"` karena browser tidak mengizinkan keduanya sekaligus.

### Endpoint Dasar

```python
@app.get("/")
async def root():
    return {"message": "PDDikti Dosen Explorer API", "version": "1.0.0", "docs": "/docs"}
```
- Endpoint root — berguna untuk mengecek apakah server berjalan.

```python
@app.get("/api/health")
async def health():
    return {"status": "ok"}
```
- Health check — biasanya dipanggil oleh sistem monitoring (Nginx, Docker, dll.) untuk memastikan server sehat.

### Global Exception Handler

```python
@app.exception_handler(Exception)
async def global_exception_handler(request, exc):
    return JSONResponse(status_code=500, content={"detail": f"Internal Server Error: {str(exc)}"})
```
- Menangkap **semua error yang tidak tertangkap** di seluruh aplikasi.
- Tanpa ini, error tidak terduga akan mengembalikan pesan "Internal Server Error" yang tidak informatif.
- Dengan ini, pesan error lengkap dikirim ke client (berguna saat development).

---

## 🛣️ Router — Kelompok Endpoint API

### `routers/auth_router.py` — Login & Sesi

Prefix semua endpoint: `/api/auth`

| Method | Path | Fungsi |
|--------|------|--------|
| POST | `/api/auth/login` | Login user, dapat token JWT |
| POST | `/api/auth/logout` | Logout, matikan sesi |
| GET | `/api/auth/me` | Cek info user yang sedang login |
| POST | `/api/auth/heartbeat` | Update timestamp aktivitas (kirim tiap 30 detik dari Flutter) |
| GET | `/api/auth/check-lock` | Cek apakah sistem sedang dikunci user lain (publik, tanpa auth) |

**Alur Login detail:**
1. User kirim `username` + `password` ke `/api/auth/login`.
2. Backend cari user di database → verifikasi password dengan bcrypt.
3. Cek apakah user non-admin dan sistem sedang dikunci user lain → tolak jika iya.
4. Matikan semua sesi lama user ini.
5. Buat token JWT baru.
6. Simpan token ke tabel `user_sessions`.
7. Update `is_online = True` dan `last_login`.
8. Catat aktivitas login ke `user_activities`.
9. Kembalikan token + data user.

**Heartbeat:**
- Setiap 30 detik, Flutter mengirim request ke `/api/auth/heartbeat`.
- Backend memperbarui `last_activity` di sesi dan tabel `users`.
- Ini mencegah user ter-logout otomatis selama masih membuka aplikasi.

---

### `routers/admin_router.py` — Manajemen User (Khusus Admin)

Prefix semua endpoint: `/api/admin`  
Semua endpoint di sini butuh role `admin`.

| Method | Path | Fungsi |
|--------|------|--------|
| GET | `/api/admin/users` | Lihat semua user dan status online-nya |
| POST | `/api/admin/users` | Buat user baru |
| PUT | `/api/admin/users/{id}` | Edit data user (username, password, role, dll.) |
| DELETE | `/api/admin/users/{id}` | Hapus user |
| POST | `/api/admin/users/{id}/force-logout` | Paksa logout user tertentu |
| GET | `/api/admin/activities` | Lihat log aktivitas semua user |

**Detail menarik:**
- Saat user dinonaktifkan (`is_active = False`) lewat PUT → semua sesinya langsung dimatikan.
- Admin utama (`username == "admin"`) tidak bisa dihapus sebagai pengaman.
- `force-logout` berguna saat user tiba-tiba tutup browser tanpa logout dan admin perlu "melepas kunci".

---

### `routers/dosen_router.py` — Data Dosen

Prefix semua endpoint: `/api/dosen`  
Semua endpoint butuh login (kecuali tidak ada yang publik di router ini).

| Method | Path | Fungsi |
|--------|------|--------|
| GET | `/api/dosen` | Daftar dosen dengan paginasi & filter |
| GET | `/api/dosen/filters` | Opsi filter yang tersedia (rumpun, jabatan, dll.) |
| GET | `/api/dosen/export` | Ekspor data ke file Excel |
| DELETE | `/api/dosen/purge` | Hapus semua data scraping dari database |
| GET | `/api/dosen/{id}` | Detail satu dosen |

**Parameter filter di `GET /api/dosen`:**
```
page, per_page    ← Paginasi
search            ← Cari nama atau NIDN
rumpun[]          ← Filter by rumpun prodi (bisa multi-pilih)
jabatan           ← Filter by jabatan fungsional
jenis_kelamin     ← L / P
pendidikan        ← S1 / S2 / S3
status            ← Status aktivitas dosen
ikatan_kerja      ← Status ikatan kerja
pt                ← Nama perguruan tinggi (pencarian fuzzy)
sort_by           ← nama / nidn / jabatan / pendidikan / rumpun
sort_order        ← asc / desc
```

**Export Excel:**
- Mendukung token lewat query param `?token=xxx` karena browser langsung membuka URL download.
- Filter yang sama dengan list dosen bisa diaplikasikan ke export.
- Memanggil `services/exporter.py` untuk menghasilkan file.

**Purge:**
- Menghapus semua data: Dosen, ProgramStudi, ProdiDetail, PerguruanTinggi.
- **Tidak** menghapus riwayat scrape job dan log-nya.
- Gagal jika ada scraping yang sedang berjalan (status = "running").

---

### `routers/scrape_router.py` — Kontrol Scraping

Prefix semua endpoint: `/api/scrape`

| Method | Path | Fungsi |
|--------|------|--------|
| POST | `/api/scrape/start` | Mulai job scraping baru |
| GET | `/api/scrape/jobs` | Lihat riwayat semua job |
| GET | `/api/scrape/jobs/{id}` | Detail satu job + 100 log terakhir |
| DELETE | `/api/scrape/jobs/{id}` | Cancel job yang sedang berjalan |
| GET | `/api/scrape/active` | Cek apakah ada scraping yang sedang berjalan |
| WS | `/api/scrape/ws/{job_id}` | **WebSocket** — stream log real-time |

**Request body `POST /api/scrape/start`:**
```json
{
    "prodi_filter": ["EKONOMI SYARIAH", "PERBANKAN SYARIAH"],
    "semesters": ["20252", "20251"],
    "pt_filter": "UIN"
}
```
- `prodi_filter` = rumpun prodi yang ingin di-scrape (wajib, minimal 1).
- `semesters` = semester yang dicari (opsional, default 10 semester terakhir).
- `pt_filter` = filter nama kampus (opsional, untuk testing per kampus).

**WebSocket `/api/scrape/ws/{job_id}`:**
```
Client → Server:  "ping"
Server → Client:  {"type": "pong"}
Server → Client:  {"type": "log", "level": "info", "message": "..."}
Server → Client:  {"type": "progress", "phase": "fetch", "current": 10, "total": 50}
Server → Client:  {"type": "done", "total_dosen": 1234}
Server → Client:  {"type": "error", "message": "..."}
Server → Client:  {"type": "cancelled"}
```
- Flutter membuka koneksi WebSocket ke endpoint ini setelah menekan "Mulai Scraping".
- Semua log dan progress update dikirim real-time tanpa perlu polling.

---

### `routers/stats_router.py` — Statistik Dashboard

Prefix semua endpoint: `/api/stats`

| Method | Path | Fungsi |
|--------|------|--------|
| GET | `/api/stats` | Statistik lengkap untuk dashboard |
| GET | `/api/stats/rumpun` | Daftar 22 rumpun resmi + jumlah dosen per rumpun |

**Response `GET /api/stats`:**
```json
{
    "total_dosen": 6500,
    "total_prodi": 450,
    "total_pt": 380,
    "total_rumpun": 22,
    "by_gender": {"Laki-Laki": 4000, "Perempuan": 2500},
    "by_jabatan": {"Lektor": 2000, "Asisten Ahli": 1500, ...},
    "by_pendidikan": {"S3": 3000, "S2": 3400, ...},
    "by_rumpun": {"EKONOMI SYARIAH": 2000, ...},
    "by_status": {"Aktif": 6000, ...},
    "last_scrape": "2026-04-18T10:00:00"
}
```

---

## 🤖 `services/scraper.py` — Mesin Scraping (Detail Lengkap)

Ini adalah file **terpanjang dan terpenting** — tempat seluruh logika pengambilan data dari API PDDikti.
Semua interaksi dengan API eksternal, normalisasi data, dan penyimpanan ke database terjadi di sini.

---

### ⚙️ Konfigurasi Konstanta di Baris Awal

```python
BASE_URL = "https://api-pddikti.kemdiktisaintek.go.id"
```
- Alamat dasar semua request ke API PDDikti resmi.
- Setiap endpoint yang dipakai nantinya ditempelkan ke belakang URL ini.
- Contoh: `f"{BASE_URL}/pencarian/prodi/ekonomi syariah"` → `https://api-pddikti.kemdiktisaintek.go.id/pencarian/prodi/ekonomi syariah`

```python
HEADERS = {
    "Origin": "https://pddikti.kemdiktisaintek.go.id",
    "Referer": "https://pddikti.kemdiktisaintek.go.id/",
    "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36",
    "Accept": "application/json",
}
```
- Setiap request ke API PDDikti **wajib menyertakan header ini**, kalau tidak API akan menolak (status 403/empty).
- `Origin` + `Referer` = membuat server API mengira request ini datang dari browser yang membuka situs resmi `pddikti.kemdiktisaintek.go.id`, bukan dari script luar.
- `User-Agent` = identitas "browser" yang diklaim. Tanpa ini banyak server API yang memblokir request otomatis.
- `Accept: application/json` = memberitahu server bahwa kita mau respons dalam format JSON.

```python
TIMEOUT = 40
```
- Maksimal **40 detik** menunggu respons API per request. Lebih dari itu → dianggap gagal.
- Nilai 40 detik dipilih karena API PDDikti kadang lambat, terutama untuk data yang besar.

```python
MAX_RETRIES = 3
RETRY_DELAY = 2
```
- Jika request gagal (timeout, koneksi putus, dll.) → coba ulang maksimal **3 kali**.
- Jeda antar retry: percobaan ke-1 tunggu 2 detik, ke-2 tunggu 4 detik, ke-3 tunggu 6 detik (backoff bertahap).

```python
REQ_DELAY = 0.15
```
- Jeda **0,15 detik** (150 milidetik) antar setiap request ke API.
- Tujuannya: tidak membombardir server PDDikti terlalu cepat agar tidak diblokir (rate limiting).

```python
DEFAULT_SEMESTERS = [
    "20252", "20251", "20242", "20241", "20232", "20231",
    "20222", "20221", "20212", "20211"
]
```
- Format kode semester PDDikti: `YYYYS` di mana `YYYY` = tahun dan `S` = nomor semester (1=ganjil, 2=genap).
- Contoh: `"20252"` = tahun 2025 semester genap (2). `"20241"` = tahun 2024 semester ganjil.
- Scraper menelusuri **10 semester terakhir** untuk memastikan dosen yang mungkin tidak muncul di semester terbaru tetap tertangkap (dosen cuti, baru aktif lagi, dll.).

> **❓ Kenapa perlu semester, padahal website PDDikti tidak menampilkan info semester ke pengguna?**
>
> Ini yang perlu dipahami: **website PDDikti memang tidak menampilkan "tahun/semester berapa dosen mengajar"** ke pengguna — itu betul.
> Tapi di balik layar, endpoint API yang dipakai website itu sendiri **wajib menerima parameter semester**:
>
> ```
> GET /dosen/homebase/{prodi_id}?semester=20252
> ```
>
> Tanpa parameter `?semester=...`, API tidak akan mengembalikan data dosen sama sekali.
> Website PDDikti secara otomatis selalu query ke semester terbaru yang ada datanya — prosesnya terjadi di balik layar, pengguna tidak tahu.
>
> **Kenapa scraper perlu loop 10 semester, bukan cukup semester terbaru saja?**
> Karena data homebase di PDDikti **bisa berbeda tiap semester**:
> - Dosen A mungkin terdaftar di semester `20252` (paling baru).
> - Dosen B sudah tidak aktif → **tidak muncul** di `20252`, tapi masih terdaftar di `20241`.
> - Dosen C baru bergabung → hanya ada di semester terbaru.
>
> Kalau scraper hanya query satu semester terbaru → banyak dosen terlewat karena dianggap "tidak aktif".
> Dengan loop 10 semester → **semua dosen yang pernah aktif dalam ~5 tahun terakhir** tertangkap.
> Duplikat (dosen yang muncul di banyak semester) dihilangkan oleh deduplikasi NIDN di STEP 3.

---

### 📋 `RUMPUN_PRODI_RESMI` — 22 Rumpun Target

```python
RUMPUN_PRODI_RESMI = [
    "AKUNTANSI SYARIAH",
    "ASURANSI SYARIAH",
    "BISNIS ISLAM",
    "EKONOMI DAN BISNIS ISLAM",
    "EKONOMI ISLAM",
    "EKONOMI SYARIAH",
    "EKONOMI SYARIAH (EKONOMI ISLAM)",
    "EKONOMI SYARIAH (MANAJEMEN SYARIAH)",
    "HUKUM EKONOMI SYARIAH (MUAMALAH)",
    "ILMU EKONOMI DAN KEUANGAN ISLAM",
    "ILMU EKONOMI ISLAM",
    "ILMU EKONOMI SYARIAH",
    "KEUANGAN ISLAM TERAPAN",
    "KEUANGAN SYARIAH",
    "MANAJEMEN BISNIS SYARIAH",
    "MANAJEMEN HAJI DAN UMROH",
    "MANAJEMEN KEUANGAN DAN PERBANKAN SYARIAH",
    "MANAJEMEN ZAKAT DAN WAKAF",
    "PARIWISATA SYARIAH",
    "PERBANKAN SYARIAH",
    "SAINS EKONOMI ISLAM",
    "ZAKAT DAN WAKAF",
]
```
- Ini adalah **whitelist resmi** — hanya prodi yang namanya (setelah normalisasi) termasuk salah satu dari 22 rumpun ini yang akan diproses.
- Prodi dengan nama lain (misalnya Manajemen, Akuntansi umum, dll.) akan **diabaikan sepenuhnya** walau muncul di hasil pencarian.

---

### 🔤 `PRODI_NORMALIZATION` — Kamus Penyamaan Nama

```python
PRODI_NORMALIZATION = {
    "AKUNTANSI SYARIAH":    "AKUNTANSI SYARIAH",
    "AKUNTANSI SYARI'AH":   "AKUNTANSI SYARIAH",
    "AKUNTANSI SYARI`AH":   "AKUNTANSI SYARIAH",
    "AKUNTANSI SYARI AH":   "AKUNTANSI SYARIAH",
    ...
    "MUAMALAH":             "HUKUM EKONOMI SYARIAH (MUAMALAH)",
    "MU'AMALAH":            "HUKUM EKONOMI SYARIAH (MUAMALAH)",
    "MU`AMALAH":            "HUKUM EKONOMI SYARIAH (MUAMALAH)",
    "MUAMALAT":             "HUKUM EKONOMI SYARIAH (MUAMALAH)",
    ...
    "EKONOMI SYARI'AH":     "EKONOMI SYARIAH",
    "EKONOMI SYARI`AH":     "EKONOMI SYARIAH",
    ...
}
```
- Di database PDDikti, nama prodi yang **secara substansi sama** bisa tertulis dengan ratusan variasi berbeda:
  - Tanda kutip tunggal berbeda: `'` vs `` ` `` vs spasi
  - Singkatan berbeda: `MUAMALAH` vs `MU'AMALAH` vs `MUA'MALAH`
  - Nama alternatif: `EKONOMI SYARIAH` vs `EKONOMI ISLAM`
- Kamus ini memetakan **semua variasi** ke satu nama baku yang ada di `RUMPUN_PRODI_RESMI`.
- Key diurutkan terpanjang dulu saat pencocokan, agar nama yang lebih spesifik dicek sebelum yang lebih pendek (mencegah `"EKONOMI SYARIAH"` mencocokkan `"EKONOMI SYARIAH (EKONOMI ISLAM)"` secara salah).

---

### 🔍 `PRODI_SEARCH_VARIANTS` — Variasi Kata Kunci Pencarian

```python
PRODI_SEARCH_VARIANTS = {
    "EKONOMI SYARIAH (EKONOMI ISLAM)":    ["EKONOMI SYARIAH", "EKONOMI ISLAM"],
    "EKONOMI SYARIAH (MANAJEMEN SYARIAH)":["EKONOMI SYARIAH", "MANAJEMEN SYARIAH"],
    "HUKUM EKONOMI SYARIAH (MUAMALAH)":   ["HUKUM EKONOMI SYARIAH", "MUAMALAH"],
}
```
- Beberapa rumpun prodi punya **dua nama berbeda** yang keduanya dipakai oleh kampus berbeda.
- Contoh: Rumpun `"HUKUM EKONOMI SYARIAH (MUAMALAH)"` di PDDikti bisa terdaftar sebagai `"HUKUM EKONOMI SYARIAH"` atau cukup `"MUAMALAH"`.
- Kamus ini memastikan scraper mencari dengan **semua kata kunci** yang relevan agar tidak ada kampus yang terlewat.

---

### 🛠️ Fungsi-Fungsi Helper

#### `get_rumpun_search_terms(rumpun)`

```python
def get_rumpun_search_terms(rumpun: str) -> list[str]:
    terms = {rumpun.strip().upper()}                  # mulai dari nama resmi
    for alias, normalized in PRODI_NORMALIZATION.items():
        if normalized == rumpun:
            terms.add(alias.strip().upper())          # tambahkan semua alias
    if rumpun in PRODI_SEARCH_VARIANTS:
        for alias in PRODI_SEARCH_VARIANTS[rumpun]:
            terms.add(alias.strip().upper())          # tambahkan variant khusus
    return sorted(terms, key=len, reverse=True)       # urut terpanjang dulu
```
- Fungsi ini **membangun daftar semua kata kunci** yang akan dikirim ke API pencarian untuk satu rumpun.
- Contoh untuk rumpun `"EKONOMI SYARIAH"`: akan menghasilkan daftar seperti:
  ```
  ["EKONOMI SYARIAH (MANAJEMEN SYARIAH)", "EKONOMI SYARIAH (EKONOMI ISLAM)",
   "EKONOMI SYARI'AH", "EKONOMI SYARI`AH", "EKONOMI SYARIAH", ...]
  ```
- Diurutkan terpanjang dulu karena kata kunci yang lebih spesifik biasanya menghasilkan pencarian lebih akurat.

#### `normalize_prodi_name(api_name)`

```python
def normalize_prodi_name(api_name: str) -> Optional[str]:
    upper = api_name.strip().replace('\xa0', ' ').upper()
    sorted_keys = sorted(PRODI_NORMALIZATION.keys(), key=len, reverse=True)
    for key in sorted_keys:
        if key in upper:
            return PRODI_NORMALIZATION[key]
    return None
```
- `.replace('\xa0', ' ')` = mengganti karakter "non-breaking space" (karakter tersembunyi yang sering ada di data web-scraped) dengan spasi biasa, agar pencocokan tidak gagal hanya karena karakter tak terlihat.
- Iterasi key dari terpanjang ke terpendek: ini **krusial** karena tanpa ini, nama pendek seperti `"EKONOMI SYARIAH"` bisa mencocokkan string yang seharusnya cocok ke `"EKONOMI SYARIAH (EKONOMI ISLAM)"`.
- Kembalikan `None` jika tidak ada yang cocok = prodi ini **bukan** salah satu rumpun target.

#### `normalize_for_search(name)`

```python
def normalize_for_search(name: str) -> str:
    name = name.replace('\xa0', ' ')
    if "/" in name:
        name = name.split("/")[0].strip()   # "EKONOMI SYARIAH / EKONOMI ISLAM" → "EKONOMI SYARIAH"
    name = re.sub(r'\(.*?\)', '', name).strip()  # hapus teks dalam kurung
    return name
```
- Menyederhanakan nama prodi untuk keperluan pencarian.
- Menghapus bagian dalam kurung: `"EKONOMI SYARIAH (EKONOMI ISLAM)"` → `"EKONOMI SYARIAH"`.
- Jika ada garis miring → ambil bagian sebelum garis miring saja.
- Tujuannya: menghasilkan kata kunci pencarian yang lebih umum dan lebih mungkin ditemukan.

#### `fetch_api(endpoint, retries)`

```python
def fetch_api(endpoint, retries=MAX_RETRIES):
    url = f"{BASE_URL}/{endpoint}"
    for attempt in range(retries):           # coba hingga 3 kali
        try:
            r = requests.get(url, headers=HEADERS, timeout=TIMEOUT)
            if r.status_code >= 400:         # 404, 500, dll → data tidak ada
                return None
            data = r.json()
            if isinstance(data, dict) and data.get("message") == "Not Found":
                return None                  # API mengembalikan {"message": "Not Found"}
            return data                      # sukses → kembalikan data
        except (requests.exceptions.RequestException, json.JSONDecodeError):
            if attempt < retries - 1:
                time.sleep(RETRY_DELAY * (attempt + 1))   # tunggu 2s, 4s, 6s
    return None                              # semua retry gagal → kembalikan None
```
- Ini adalah **satu-satunya fungsi** yang langsung menyentuh jaringan/internet.
- Semua 4 step scraping memanggil fungsi ini.
- `requests.get` bersifat **sinkron/blocking** → maka selalu dipanggil dengan `await asyncio.to_thread(fetch_api, ...)` agar tidak membekukan seluruh server saat menunggu respons.
- Penanganan `None`: semua step di scraper selalu mengecek `if not data:` sebelum memproses hasil, sehingga jika API tidak merespons, scraping **lanjut ke item berikutnya** tanpa crash.

#### `send_log(job_id, level, message, db)`

```python
async def send_log(job_id, level, message, db):
    log = ScrapeLog(job_id=job_id, level=level, message=message)
    db.add(log)
    await db.commit()
    await broadcast_to_job(job_id, {
        "type": "log", "level": level, "message": message,
        "timestamp": datetime.now(timezone.utc).isoformat(),
    })
```
- Dipanggil ratusan kali selama proses scraping.
- **Dua hal terjadi sekaligus**: pesan disimpan ke tabel `scrape_log` di database DAN dikirim real-time ke Flutter lewat WebSocket.
- Level: `"info"` (biru), `"success"` (hijau), `"warning"` (kuning), `"error"` (merah).

#### `send_progress(job_id, data)`

```python
async def send_progress(job_id, data):
    data["type"] = "progress"
    await broadcast_to_job(job_id, data)
```
- Mengirim update progress ke Flutter via WebSocket — **tidak** disimpan ke database.
- Flutter menggunakan data ini untuk memperbarui progress bar dan counter di UI.

---

### 🔄 `run_scraping_job` — Fungsi Utama (4 STEP Detail)

Ini adalah **jantung scraper**. Fungsi ini dijalankan sebagai asyncio background task.

```python
async def run_scraping_job(
    job_id: int,
    prodi_filter: List[str],    # contoh: ["EKONOMI SYARIAH", "PERBANKAN SYARIAH"]
    semesters: Optional[List[str]] = None,
    pt_filter: Optional[str] = None,   # opsional, filter nama kampus
):
    semesters = semesters or DEFAULT_SEMESTERS  # pakai 10 semester default jika tidak diisi
    async with AsyncSessionLocal() as db:       # buka satu sesi database untuk seluruh proses
```
- `job_id` = ID record di tabel `scrape_job` yang sudah dibuat sebelum fungsi ini dipanggil.
- Seluruh proses berjalan dalam **satu sesi database** (`AsyncSessionLocal`) yang sama — lebih efisien.

---

#### 📍 STEP 1 — Discovery: Temukan Semua Prodi Nasional

**Tujuan**: Mendapat daftar semua prodi di seluruh Indonesia yang termasuk rumpun yang dipilih, beserta ID uniknya.

**Endpoint API yang dipanggil:**
```
GET https://api-pddikti.kemdiktisaintek.go.id/pencarian/prodi/{keyword}
```

**Contoh URL nyata:**
```
https://api-pddikti.kemdiktisaintek.go.id/pencarian/prodi/EKONOMI SYARIAH
https://api-pddikti.kemdiktisaintek.go.id/pencarian/prodi/EKONOMI SYARI'AH
https://api-pddikti.kemdiktisaintek.go.id/pencarian/prodi/EKONOMI ISLAM
```

**Contoh respons JSON dari API:**
```json
[
  {
    "id":       "d0a5c1b2-xxxx-xxxx-xxxx-xxxxxxxxxxxx",
    "nama":     "EKONOMI SYARIAH",
    "jenjang":  "S1",
    "pt":       "UNIVERSITAS ISLAM NEGERI SUNAN KALIJAGA",
    "pt_singkat": "UIN SUKA"
  },
  {
    "id":       "a1b2c3d4-xxxx-xxxx-xxxx-xxxxxxxxxxxx",
    "nama":     "EKONOMI SYARI'AH",
    "jenjang":  "S2",
    "pt":       "INSTITUT AGAMA ISLAM NEGERI KUDUS",
    "pt_singkat": "IAIN KUDUS"
  }
]
```

**Cara memproses setiap item dari respons:**
```python
pid      = item.get("id", "")           # ← ID unik prodi di PDDikti (UUID)
nama     = item.get("nama", "")         # ← Nama prodi apa adanya dari API
pt_name  = item.get("pt", "")           # ← Nama kampus lengkap
jenjang  = item.get("jenjang", "")      # ← Jenjang: S1, S2, S3, D3, D4
pt_singkat = item.get("pt_singkat", "") # ← Nama singkat kampus
```

**Filter yang diterapkan:**
```python
if not pid or not nama or not pt_name:
    continue                            # ← Lewati jika data tidak lengkap

if pid in seen_ids:
    continue                            # ← Lewati jika ID ini sudah pernah muncul (duplikat)

normalized = normalize_prodi_name(nama)
if normalized != rumpun:
    continue                            # ← Lewati jika nama prodi tidak termasuk rumpun target

if pt_filter and pt_filter.strip().upper() not in pt_name.upper():
    continue                            # ← Lewati jika nama kampus tidak cocok filter (opsional)
```

**Data yang disimpan sementara di memori (list `resolved`):**
```python
resolved.append({
    "id":           pid,         # ID prodi PDDikti — dipakai di STEP 2 & 3
    "nama":         nama,        # Nama prodi asli dari API
    "jenjang":      jenjang,     # S1/S2/S3/dll
    "pt":           pt_name,     # Nama kampus lengkap
    "pt_singkat":   pt_singkat,  # Nama singkat kampus
    "target_prodi": nama,        # Sama dengan nama (referensi pencarian)
    "target_pt":    pt_name,     # Sama dengan pt (referensi pencarian)
    "rumpun":       rumpun,      # Nama rumpun baku yang sudah dinormalisasi
})
```
> **Data ini TIDAK langsung ke database** — hanya disimpan di RAM sementara.
> Yang update ke database hanya counter `total_prodi` di tabel `scrape_job`.

**Update ke tabel `scrape_job` setelah tiap rumpun selesai:**
```python
await db.execute(
    update(ScrapeJob).where(ScrapeJob.id == job_id).values(
        total_prodi=len(resolved),      # ← total prodi yang berhasil ditemukan
        resolved_prodi=len(resolved),   # ← sama, dipakai untuk progress bar
    )
)
```

**Hasil akhir STEP 1:**
- List `resolved` berisi misalnya 500 prodi dari seluruh Indonesia.
- Setiap item punya `id` (UUID dari PDDikti) yang akan dipakai di step berikutnya.

---

#### 📋 STEP 2 — Ambil Detail Prodi & Simpan ke Database

**Tujuan**: Untuk setiap prodi di `resolved`, ambil detail lengkapnya dari API dan simpan ke tabel `prodi_detail` dan `perguruan_tinggi`.

**Endpoint 1 — Detail Prodi:**
```
GET https://api-pddikti.kemdiktisaintek.go.id/prodi/detail/{prodi_id}
```

**Contoh respons dari API:**
```json
{
  "kode_prodi":        "74201",
  "status":            "Aktif",
  "akreditasi":        "Baik Sekali",
  "status_akreditasi": "Terakreditasi",
  "provinsi":          "DI YOGYAKARTA",
  "id_sp":             "abc123-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
}
```

**Cara mengambil setiap field:**
```python
kode_prodi          = prodi_detail.get("kode_prodi", "")        # ← Kode prodi nasional
keterangan          = prodi_detail.get("status", "") or "Aktif" # ← "Aktif" / "Tidak Aktif"
akreditasi_val      = prodi_detail.get("akreditasi", "")        # ← "Unggul"/"Baik Sekali"/"Baik"/dll
status_akreditasi_val = prodi_detail.get("status_akreditasi", "") # ← "Terakreditasi"/"Belum Terakreditasi"
provinsi_prodi      = prodi_detail.get("provinsi", "")          # ← Nama provinsi kampus
pt_sp_id            = prodi_detail.get("id_sp", "")             # ← ID unik kampus → dipakai untuk fetch detail PT
```

**Endpoint 2 — Detail Kampus (PT):**
```
GET https://api-pddikti.kemdiktisaintek.go.id/pt/detail/{id_sp}
```

**Contoh respons:**
```json
{
  "status_pt":    "Perguruan Tinggi Swasta",
  "kelompok":     "NON PTKIN",
  "pembina":      "DIKTI",
  "provinsi_pt":  "JAWA BARAT",
  "akreditasi_pt": "B"
}
```

**Cara mengambil setiap field:**
```python
pt_info = {
    "status_pt":    pt_raw.get("status_pt", ""),      # ← PTN / PTS (diolah lagi di bawah)
    "kelompok":     pt_raw.get("kelompok", ""),        # ← NON PTKIN / PTKIN
    "pembina":      pt_raw.get("pembina", ""),         # ← DIKTI / DIKTIS / KEMENAG
    "provinsi":     pt_raw.get("provinsi_pt", ""),     # ← Nama provinsi
    "akreditasi_pt":pt_raw.get("akreditasi_pt", ""),   # ← Akreditasi kampus (A/B/C/Unggul)
}
```

> **Penting — Cache Kampus**: `pt_detail_cache` menyimpan hasil fetch per kampus.
> Jika ada 50 prodi dari kampus yang sama, fetch detail kampus hanya dilakukan **1 kali**,
> sisanya langsung ambil dari cache. Ini menghemat ratusan request ke API.

**Endpoint 3 — Jumlah Dosen Homebase (untuk kolom `jumlah_dosen`):**
```
GET https://api-pddikti.kemdiktisaintek.go.id/dosen/homebase/{prodi_id}?semester={sem}
```
```python
for sem in semesters:
    homebase = fetch_api(f"dosen/homebase/{prodi_id}?semester={sem}")
    if homebase and isinstance(homebase, list) and len(homebase) > 0:
        jumlah_dosen = len(homebase)          # ← hitung jumlah item di list
        prodi["semester_terakhir"] = sem      # ← catat semester mana yang punya data
        break                                 # ← setelah ketemu stop, pakai semester paling baru
```
- Hanya mengambil dari **semester pertama yang ada datanya** (paling baru).

**Logika Derivasi Klasifikasi Kampus (tidak dari API langsung, tapi dihitung):**
```python
status_pt = pt_info.get("status_pt", "").upper()
ptn_pts   = "PTN" if "NEGERI" in status_pt or status_pt == "PTN" else "PTS"
# → Jika kata "NEGERI" ada di status_pt → "PTN", selainnya "PTS"

kelompok = pt_info.get("kelompok", "").upper()
pembina  = pt_info.get("pembina", "").upper()
ptkin    = "PTKIN" if "PTKIN" in kelompok or "AGAMA" in pembina or "KEMENAG" in pembina else "NON PTKIN"
# → Jika kelompok mengandung "PTKIN" ATAU pembina mengandung "AGAMA"/"KEMENAG" → "PTKIN"

dikti    = "DIKTIS" if ptkin == "PTKIN" else "DIKTI"
# → PTKIN selalu dibina DIKTIS, NON PTKIN dibina DIKTI

provinsi_final = pt_info.get("provinsi", "") or provinsi_prodi
# → Pakai provinsi dari data PT, fallback ke provinsi prodi jika PT tidak punya data
```

**Simpan ke Tabel `perguruan_tinggi` (Get or Create):**
```python
pt_obj = await db.execute(select(PerguruanTinggi).where(PerguruanTinggi.nama == pt_name))
pt_obj = pt_obj.scalar_one_or_none()

if not pt_obj:
    # Belum ada → buat baru
    pt_obj = PerguruanTinggi(
        nama      = pt_name,        # ← kolom: nama (dari item["pt"] di STEP 1)
        provinsi  = provinsi_final, # ← kolom: provinsi (dari API pt/detail atau prodi/detail)
        status_pt = ptn_pts,        # ← kolom: status_pt → "PTN" atau "PTS"
        kelompok  = ptkin,          # ← kolom: kelompok → "PTKIN" atau "NON PTKIN"
        pembina   = dikti,          # ← kolom: pembina → "DIKTI" atau "DIKTIS"
    )
    db.add(pt_obj)
    await db.flush()    # ← flush (bukan commit) supaya pt_obj.id langsung tersedia
else:
    # Sudah ada → update kolom yang masih kosong saja (tidak timpa yang sudah ada)
    if not pt_obj.status_pt: pt_obj.status_pt = ptn_pts
    if not pt_obj.kelompok:  pt_obj.kelompok  = ptkin
    if not pt_obj.pembina:   pt_obj.pembina   = dikti
    if not pt_obj.provinsi:  pt_obj.provinsi  = provinsi_final
```

**Simpan ke Tabel `prodi_detail`:**
```python
pd_obj = ProdiDetail(
    pddikti_id       = prodi_id,          # ← kolom: pddikti_id (UUID dari API pencarian/prodi)
    pt_id            = pt_obj.id,         # ← kolom: pt_id (FK ke tabel perguruan_tinggi)
    nama_prodi       = prodi_nama,        # ← kolom: nama_prodi (nama asli dari API)
    rumpun           = rumpun,            # ← kolom: rumpun (nama rumpun baku, dari STEP 1)
    jenjang          = prodi["jenjang"],  # ← kolom: jenjang (S1/S2/S3, dari STEP 1)
    kode_prodi       = kode_prodi,        # ← kolom: kode_prodi (dari API prodi/detail → "kode_prodi")
    jumlah_dosen     = jumlah_dosen,      # ← kolom: jumlah_dosen (dihitung dari panjang list homebase)
    keterangan       = keterangan,        # ← kolom: keterangan (dari API prodi/detail → "status")
    akreditasi       = akreditasi_val,    # ← kolom: akreditasi (dari API prodi/detail → "akreditasi")
    status_akreditasi= status_akreditasi_val or (
                         "Belum Terakreditasi" if not akreditasi_val else "Terakreditasi"
                       ),                 # ← kolom: status_akreditasi (dari API atau dihitung)
    ptn_pts          = ptn_pts,           # ← kolom: ptn_pts → "PTN" atau "PTS" (dihitung)
    ptkin_non_ptkin  = ptkin,             # ← kolom: ptkin_non_ptkin → "PTKIN"/"NON PTKIN" (dihitung)
    dikti_diktis     = dikti,             # ← kolom: dikti_diktis → "DIKTI"/"DIKTIS" (dihitung)
    provinsi         = provinsi_final,    # ← kolom: provinsi (dari API pt/detail atau prodi/detail)
    semester_terakhir= prodi.get("semester_terakhir", ""),  # ← kolom: semester_terakhir (dari homebase)
)
db.add(pd_obj)
```

**Kapan commit dilakukan:**
```python
if prodi_saved_count % 25 == 0:
    await db.commit()    # ← commit ke database setiap 25 prodi tersimpan
```
- Tidak commit satu per satu (terlalu lambat) dan tidak menunggu semua selesai (terlalu berisiko jika error).
- Setiap 25 prodi = keseimbangan antara kecepatan dan keamanan data.

---

#### 👥 STEP 3 — Kumpulkan Daftar Dosen Unik dari Semua Prodi

**Tujuan**: Ambil nama dosen dari semua prodi yang ditemukan, deduplikasi, simpan sementara di memori.

**Endpoint API yang dipanggil:**
```
GET https://api-pddikti.kemdiktisaintek.go.id/dosen/homebase/{prodi_id}?semester={sem}
```

**Contoh URL nyata:**
```
https://api-pddikti.kemdiktisaintek.go.id/dosen/homebase/d0a5c1b2-xxxx?semester=20252
https://api-pddikti.kemdiktisaintek.go.id/dosen/homebase/d0a5c1b2-xxxx?semester=20251
```

**Contoh respons dari API (berupa list/array):**
```json
[
  {
    "nidn":           "0101018001",
    "nama_dosen":     "Ahmad Fauzi",
    "nuptk":          "1234567890123456",
    "pendidikan":     "S3",
    "status_aktif":   "Aktif",
    "status_pegawai": "Dosen Tetap",
    "ikatan_kerja":   "Dosen Tetap PNS"
  },
  {
    "nidn":           "0202029002",
    "nama_dosen":     "Siti Rahmawati",
    "nuptk":          "",
    "pendidikan":     "S2",
    "status_aktif":   "Aktif",
    "status_pegawai": "Dosen Tetap",
    "ikatan_kerja":   "Dosen Tetap Non PNS"
  }
]
```

**Cara memproses setiap dosen dari respons:**
```python
nidn  = d.get("nidn", "")             # ← NIDN dosen (bisa kosong)
nama  = d.get("nama_dosen", "")       # ← Nama dosen
pt    = prodi["pt"]                   # ← Nama kampus (dari data prodi di resolved)
```

**Logika deduplikasi:**
```python
if nidn:
    key = f"nidn:{nidn}"              # ← jika punya NIDN → pakai NIDN sebagai kunci unik
elif nama:
    key = f"nama:{nama.upper()}|pt:{pt.upper()}"  # ← tidak punya NIDN → pakai nama+kampus
else:
    continue                          # ← tidak punya NIDN dan nama → skip, data tidak berguna

if key in seen_global:
    skip_count += 1
    continue                          # ← sudah pernah muncul di prodi/semester lain → skip

seen_global.add(key)                  # ← tandai sudah diproses
```
- `seen_global` adalah Python `set` — pengecekan `in` di set sangat cepat O(1).
- Satu dosen bisa mengajar di beberapa prodi atau muncul di beberapa semester → deduplikasi ini memastikan data dosen hanya masuk **satu kali** ke database.

**Data yang disimpan ke list `all_dosen` (masih di memori, belum ke DB):**
```python
all_dosen.append({
    "nidn":           nidn,                       # ← dari API → d["nidn"]
    "nama_dosen":     nama,                       # ← dari API → d["nama_dosen"]
    "nuptk":          d.get("nuptk", ""),         # ← dari API → d["nuptk"]
    "pendidikan":     d.get("pendidikan", ""),    # ← dari API → d["pendidikan"]
    "status_aktif":   d.get("status_aktif", ""),  # ← dari API → d["status_aktif"]
    "status_pegawai": d.get("status_pegawai", ""),# ← dari API → d["status_pegawai"]
    "ikatan_kerja":   d.get("ikatan_kerja", ""),  # ← dari API → d["ikatan_kerja"]
    "rumpun_prodi":   rumpun,                     # ← dari data prodi (STEP 1)
    "prodi_api":      prodi["nama"],              # ← nama prodi (dari STEP 1)
    "jenjang_prodi":  prodi["jenjang"],           # ← jenjang prodi (dari STEP 1)
    "pt_asal":        prodi["pt"],                # ← nama kampus (dari STEP 1)
})
```

**Kenapa looping 10 semester?**
```python
for prodi in resolved:                     # loop semua prodi
    for sem in semesters:                  # loop 10 semester per prodi
        data = fetch_api(f"dosen/homebase/{prodi_id}?semester={sem}")
```
- Di PDDikti, data homebase per semester bisa berbeda — dosen yang tidak terdaftar di semester terbaru mungkin terdaftar di semester lama.
- Dengan looping 10 semester, kita memastikan **semua dosen yang pernah aktif** dalam 5 tahun terakhir tertangkap.
- Total request API di STEP 3 = jumlah prodi × 10 semester (misal 500 prodi × 10 = 5.000 request).

---

#### 💾 STEP 4 — Fetch Profil Lengkap & Simpan ke Database

**Tujuan**: Untuk setiap dosen di `all_dosen`, cari profil detailnya dari API lalu simpan ke database.

**Dua endpoint yang dipakai secara berurutan:**

**Endpoint 1 — Cari ID Dosen:**
```
GET https://api-pddikti.kemdiktisaintek.go.id/pencarian/dosen/{nidn_atau_nama}
```
- Dipanggil dengan NIDN jika ada, dengan nama jika tidak.

**Contoh respons (list hasil pencarian):**
```json
[
  {
    "id":         "xyz-uuid-xxxx",
    "nidn":       "0101018001",
    "nama":       "Ahmad Fauzi",
    "pt":         "UIN SUNAN KALIJAGA",
    "prodi":      "EKONOMI SYARIAH"
  }
]
```

**Cara cocokkan hasil pencarian:**
```python
for sr in search_results:
    if nidn and sr.get("nidn", "") == nidn:
        search_id = sr.get("id", "")   # ← cocok via NIDN → ambil ID-nya
        break
    if not search_id and sr.get("nama", "").upper() == nama.upper():
        search_id = sr.get("id", "")   # ← cocok via nama (fallback)
if not search_id and search_results:
    search_id = search_results[0].get("id", "")  # ← ambil hasil pertama jika tidak ada yang cocok
```

**Endpoint 2 — Profil Lengkap Dosen:**
```
GET https://api-pddikti.kemdiktisaintek.go.id/dosen/profile/{search_id}
```

**Contoh respons dari API:**
```json
{
  "id":                   "xyz-uuid-xxxx",
  "nidn":                 "0101018001",
  "nama_dosen":           "Ahmad Fauzi, M.Ag.",
  "jenis_kelamin":        "Laki-Laki",
  "jabatan_akademik":     "Lektor Kepala",
  "pendidikan_tertinggi": "S3",
  "status_ikatan_kerja":  "Dosen Tetap PNS",
  "status_aktivitas":     "Aktif"
}
```

**Cara mengambil setiap field dari profil:**
```python
profile_data.get("id")                       # ← untuk kolom pddikti_id
profile_data.get("nama_dosen", nama)         # ← nama lengkap (fallback ke nama dari STEP 3)
profile_data.get("jenis_kelamin", "")        # ← "Laki-Laki" / "Perempuan"
profile_data.get("jabatan_akademik", "")     # ← "Tenaga Pengajar"/"Asisten Ahli"/"Lektor"/"Lektor Kepala"/"Guru Besar"
profile_data.get("pendidikan_tertinggi", dosen_data["pendidikan"])  # ← "S1"/"S2"/"S3" (fallback ke data STEP 3)
profile_data.get("status_ikatan_kerja", dosen_data["ikatan_kerja"]) # ← fallback ke data STEP 3
profile_data.get("status_aktivitas", dosen_data["status_aktif"])    # ← fallback ke data STEP 3
```
- Perhatikan pola `get("field", fallback)` → jika API tidak mengembalikan field ini, pakai data yang sudah ada dari STEP 3. Data tidak pernah kosong jika ada alternatif.

**Simpan/Get Tabel `perguruan_tinggi` (untuk dosen):**
```python
pt_obj = await db.execute(select(PerguruanTinggi).where(PerguruanTinggi.nama == pt_name))
pt_obj = pt_obj.scalar_one_or_none()
if not pt_obj:
    pt_obj = PerguruanTinggi(nama=pt_name)  # ← kolom: nama saja (minimal, karena data PT sudah diisi di STEP 2)
    db.add(pt_obj)
    await db.flush()
```
- Pada STEP 4 ini, kemungkinan besar PT sudah ada di database dari STEP 2.
- `flush()` = SQL INSERT dieksekusi ke server MySQL, ID terbentuk, tapi belum `COMMIT`. Diperlukan agar `pt_obj.id` tersedia untuk dipakai di baris berikutnya.

**Simpan/Get Tabel `program_studi`:**
```python
prodi_obj = await db.execute(
    select(ProgramStudi).where(
        ProgramStudi.nama == prodi_api_name,
        ProgramStudi.pt_id == pt_obj.id,   # ← kombinasi nama prodi + kampus = unik
    )
)
prodi_obj = prodi_obj.scalar_one_or_none()
if not prodi_obj:
    prodi_obj = ProgramStudi(
        nama    = prodi_api_name,       # ← kolom: nama (nama prodi dari STEP 1)
        rumpun  = rumpun,               # ← kolom: rumpun (nama rumpun baku)
        jenjang = dosen_data["jenjang_prodi"],  # ← kolom: jenjang (S1/S2/dll)
        pt_id   = pt_obj.id,            # ← kolom: pt_id (FK ke perguruan_tinggi)
    )
    db.add(prodi_obj)
    await db.flush()
```

**Simpan ke Tabel `dosen` — Baris Utama:**
```python
dosen_obj = Dosen(
    pddikti_id         = profile_data.get("id"),
    # ↑ kolom: pddikti_id → UUID dosen dari API dosen/profile (bisa None jika pencarian gagal)

    nidn               = nidn or None,
    # ↑ kolom: nidn → dari STEP 3 d["nidn"], diset None jika string kosong

    nuptk              = dosen_data["nuptk"] or None,
    # ↑ kolom: nuptk → dari STEP 3 d["nuptk"] (Nomor Unik Pendidik dan Tenaga Kependidikan)

    nama               = profile_data.get("nama_dosen", nama),
    # ↑ kolom: nama → diutamakan dari profil lengkap (bisa berbeda/lebih lengkap dari STEP 3)

    jenis_kelamin      = profile_data.get("jenis_kelamin", ""),
    # ↑ kolom: jenis_kelamin → "Laki-Laki" atau "Perempuan", dari API dosen/profile

    jabatan_fungsional = profile_data.get("jabatan_akademik", ""),
    # ↑ kolom: jabatan_fungsional → "Tenaga Pengajar"/"Asisten Ahli"/"Lektor"/
    #   "Lektor Kepala"/"Guru Besar", dari API dosen/profile → key "jabatan_akademik"

    pendidikan_terakhir= profile_data.get("pendidikan_tertinggi", dosen_data["pendidikan"]),
    # ↑ kolom: pendidikan_terakhir → dari API dosen/profile → key "pendidikan_tertinggi"
    #   Fallback: dari STEP 3 d["pendidikan"]

    status_ikatan_kerja= profile_data.get("status_ikatan_kerja", dosen_data["ikatan_kerja"]),
    # ↑ kolom: status_ikatan_kerja → dari API dosen/profile → key "status_ikatan_kerja"
    #   Contoh nilai: "Dosen Tetap PNS", "Dosen Tetap Non PNS", "Dosen Tidak Tetap"
    #   Fallback: dari STEP 3 d["ikatan_kerja"]

    status_aktivitas   = profile_data.get("status_aktivitas", dosen_data["status_aktif"]),
    # ↑ kolom: status_aktivitas → dari API dosen/profile → key "status_aktivitas"
    #   Contoh nilai: "Aktif", "Tidak Aktif"
    #   Fallback: dari STEP 3 d["status_aktif"]

    pt_id              = pt_obj.id,
    # ↑ kolom: pt_id → FK ke tabel perguruan_tinggi (ID yang baru saja di-flush/insert)

    prodi_id           = prodi_obj.id,
    # ↑ kolom: prodi_id → FK ke tabel program_studi (ID yang baru saja di-flush/insert)

    rumpun_prodi       = rumpun,
    # ↑ kolom: rumpun_prodi → nama rumpun baku dari RUMPUN_PRODI_RESMI
)
db.add(dosen_obj)
saved_count += 1
```

**Kapan commit dilakukan:**
```python
if saved_count % 50 == 0:
    await db.commit()   # ← commit setiap 50 dosen tersimpan
```
- Lebih besar dari STEP 2 (25) karena STEP 4 lebih berat: setiap dosen membutuhkan 2 request API.
- Commit per 50 menjaga memori tidak terlalu penuh dan data tidak hilang jika terjadi crash.

**Setelah semua dosen selesai — Update final di tabel `scrape_job`:**
```python
await db.execute(
    update(ScrapeJob).where(ScrapeJob.id == job_id).values(
        status           = "completed",                    # ← status berubah dari "running" ke "completed"
        completed_at     = datetime.now(timezone.utc),    # ← waktu selesai dicatat
        total_dosen      = saved_count,                   # ← total dosen yang berhasil disimpan
        new_dosen        = saved_count,                   # ← sama dengan total (ini job pertama)
        skipped_dosen    = skip_count,                    # ← dosen yang di-skip (duplikat NIDN)
        total_prodi_detail = prodi_saved_count,           # ← total prodi detail tersimpan
        new_prodi_detail   = prodi_saved_count,           # ← sama
    )
)
```

---

### 🚨 Penanganan Error & Pembatalan

```python
except asyncio.CancelledError:
    # ← Dilempar saat user menekan tombol "Cancel" di Flutter
    # ← running_tasks[job_id].cancel() dari scrape_router.py melempar error ini
    await send_log(job_id, "warning", "⚠️ Scraping dibatalkan", db)
    await db.execute(
        update(ScrapeJob).where(ScrapeJob.id == job_id).values(
            status        = "cancelled",
            completed_at  = datetime.now(timezone.utc),
            error_message = "Dibatalkan",
        )
    )
    await db.commit()

except Exception as e:
    # ← Error tak terduga: koneksi database putus, memory error, bug kode, dll.
    error_msg = str(e)
    await send_log(job_id, "error", f"❌ Error: {error_msg}", db)
    await _fail_job(db, job_id, error_msg)
    # ← _fail_job: update status="failed", simpan pesan error, broadcast ke WebSocket
```

- `asyncio.CancelledError` ditangkap **terpisah** dari `Exception` biasa karena pembatalan oleh user adalah skenario normal, bukan bug.
- Job **tidak pernah stuck** di status `"running"` selamanya — selalu berakhir dengan salah satu dari: `completed`, `cancelled`, atau `failed`.

---

### 📊 Ringkasan: Dari API Mana, Field Apa, Masuk Kolom Mana

| Tabel DB | Kolom | Sumber API | Key dari Respons |
|---|---|---|---|
| `perguruan_tinggi` | `nama` | `pencarian/prodi/{kw}` | `item["pt"]` |
| `perguruan_tinggi` | `provinsi` | `pt/detail/{id_sp}` | `"provinsi_pt"` |
| `perguruan_tinggi` | `status_pt` | Dihitung dari | `pt_detail["status_pt"]` |
| `perguruan_tinggi` | `kelompok` | `pt/detail/{id_sp}` | `"kelompok"` |
| `perguruan_tinggi` | `pembina` | `pt/detail/{id_sp}` | `"pembina"` |
| `prodi_detail` | `pddikti_id` | `pencarian/prodi/{kw}` | `item["id"]` |
| `prodi_detail` | `nama_prodi` | `pencarian/prodi/{kw}` | `item["nama"]` |
| `prodi_detail` | `rumpun` | Dari kode (baku) | Hasil `normalize_prodi_name()` |
| `prodi_detail` | `jenjang` | `pencarian/prodi/{kw}` | `item["jenjang"]` |
| `prodi_detail` | `kode_prodi` | `prodi/detail/{id}` | `"kode_prodi"` |
| `prodi_detail` | `keterangan` | `prodi/detail/{id}` | `"status"` |
| `prodi_detail` | `akreditasi` | `prodi/detail/{id}` | `"akreditasi"` |
| `prodi_detail` | `status_akreditasi` | `prodi/detail/{id}` | `"status_akreditasi"` |
| `prodi_detail` | `jumlah_dosen` | `dosen/homebase/{id}?semester=` | `len(list respons)` |
| `prodi_detail` | `semester_terakhir` | `dosen/homebase/{id}?semester=` | Semester pertama yang ada data |
| `prodi_detail` | `ptn_pts` | Dihitung | Dari `status_pt` PT |
| `prodi_detail` | `ptkin_non_ptkin` | Dihitung | Dari `kelompok`/`pembina` PT |
| `prodi_detail` | `dikti_diktis` | Dihitung | Turunan dari `ptkin_non_ptkin` |
| `program_studi` | `nama` | `pencarian/prodi/{kw}` | `item["nama"]` |
| `program_studi` | `rumpun` | Dari kode (baku) | Hasil `normalize_prodi_name()` |
| `program_studi` | `jenjang` | `pencarian/prodi/{kw}` | `item["jenjang"]` |
| `dosen` | `pddikti_id` | `dosen/profile/{id}` | `"id"` |
| `dosen` | `nidn` | `dosen/homebase/{id}?semester=` | `d["nidn"]` |
| `dosen` | `nuptk` | `dosen/homebase/{id}?semester=` | `d["nuptk"]` |
| `dosen` | `nama` | `dosen/profile/{id}` | `"nama_dosen"` |
| `dosen` | `jenis_kelamin` | `dosen/profile/{id}` | `"jenis_kelamin"` |
| `dosen` | `jabatan_fungsional` | `dosen/profile/{id}` | `"jabatan_akademik"` |
| `dosen` | `pendidikan_terakhir` | `dosen/profile/{id}` | `"pendidikan_tertinggi"` |
| `dosen` | `status_ikatan_kerja` | `dosen/profile/{id}` | `"status_ikatan_kerja"` |
| `dosen` | `status_aktivitas` | `dosen/profile/{id}` | `"status_aktivitas"` |
| `dosen` | `rumpun_prodi` | Dari kode (baku) | Dari list `prodi_filter` |

---

## 📊 `services/exporter.py` — Generator Excel

File ini membuat **file Excel yang rapi dan berformat** dari data dosen.

```python
COLOR_HEADER = "1F4E79"    ← Biru tua untuk header kolom
COLOR_ALT_ROW = "D6E4F0"   ← Biru muda untuk baris selang-seling
```

**Struktur file Excel yang dihasilkan:**
```
Baris 1: Judul "DATA DOSEN PROGRAM STUDI RUMPUN EKONOMI SYARIAH"
Baris 2: Sumber dan tanggal ekspor
Baris 3: Total dosen
Baris 4: (kosong)
Baris 5: Header kolom (No, Nama, NIDN, Perguruan Tinggi, ...)
Baris 6+: Data dosen (dengan baris selang-seling berwarna biru muda)
```

**Kolom yang diekspor:**
1. No (nomor urut)
2. Nama
3. NIDN
4. Perguruan Tinggi
5. Jabatan Fungsional
6. Status Ikatan Kerja
7. Jenis Kelamin
8. Rumpun Prodi
9. Pendidikan Terakhir
10. Status Aktivitas

```python
return io.BytesIO(wb_bytes)
```
- File tidak disimpan ke disk. Langsung dikembalikan sebagai stream di memori → dikirim langsung ke client.

---

## 🔄 `migrate.py` — Migrasi Database Manual

Script satu kali pakai untuk menambahkan kolom baru ke tabel yang sudah ada di server production.

```python
MIGRATIONS = [
    "ALTER TABLE `scrape_job` ADD COLUMN `total_prodi_detail` INTEGER DEFAULT 0",
    ...
]
```
- Berisi query SQL `ALTER TABLE` untuk menambahkan kolom baru.

```python
except pymysql.err.OperationalError as e:
    if e.args[0] == 1060:  # Duplicate column name
        print(f"⏭️  Column already exists, skipping")
```
- Error 1060 = kolom sudah ada. Ini aman — script tidak akan crash, hanya di-skip.
- Artinya script ini **bisa dijalankan berkali-kali** tanpa masalah.

**Cara pakai:**
```bash
cd backend/api_pddikti_scrapping
python3 migrate.py
```
- `pymysql` dipakai di sini (bukan `aiomysql`) karena script ini adalah sinkron/blocking — tidak perlu async.

---

## 🔁 Alur Lengkap dari Klik "Mulai Scraping" hingga Data Tersimpan

```
User klik "Mulai Scraping" di Flutter
    ↓
Flutter POST /api/scrape/start  (token JWT di header)
    ↓
auth.py: get_current_user() → validasi token, cek sesi aktif
    ↓
scrape_router.py: start_scrape()
    → Cek tidak ada job running lain
    → Buat record ScrapeJob (status="running") di database
    → Jalankan run_scraping_job() sebagai asyncio background task
    ↓
Flutter buka WebSocket ke /api/scrape/ws/{job_id}
    ↓
Background task: services/scraper.py → run_scraping_job()
    ├── STEP 1: Pencarian prodi nasional
    │       fetch_api("pencarian/prodi/{keyword}") × N keyword
    │       → Filter dan normalize nama prodi
    │       → Kirim progress via WebSocket
    │
    ├── STEP 2: Detail prodi & kampus
    │       fetch_api("prodi/detail/{id}") per prodi
    │       fetch_api("pt/detail/{sp_id}") per kampus (cached)
    │       → Simpan ke tabel prodi_detail & perguruan_tinggi
    │       → Kirim progress via WebSocket
    │
    ├── STEP 3: Kumpulkan daftar dosen
    │       fetch_api("dosen/homebase/{prodi_id}?semester={sem}") × prodi × semester
    │       → Deduplikasi NIDN
    │       → Kirim progress via WebSocket
    │
    └── STEP 4: Profil dosen & simpan
            fetch_api("pencarian/dosen/{nidn}") → cari ID dosen
            fetch_api("dosen/profile/{id}") → profil lengkap
            → Simpan ke tabel dosen
            → commit() setiap 50 dosen
            → Kirim progress via WebSocket
                ↓
            ScrapeJob diupdate: status="completed"
            WebSocket kirim: {"type": "done", ...}
                ↓
Flutter menerima "done" → tampilkan notifikasi selesai
```

---

## 🛡️ Keamanan yang Diterapkan

| Mekanisme | Implementasi |
|-----------|-------------|
| Password hashing | bcrypt satu arah di `auth.py` |
| Token JWT | Ditandatangani dengan secret key, expire 8 jam |
| Session management | Token disimpan di DB, satu sesi aktif per user |
| Auto-logout inaktivitas | Background task cek setiap 1 menit, timeout 30 menit |
| Single-user lock | Cek di setiap login, admin bisa bypass |
| Role-based access | Decorator `get_admin_user` di endpoint admin |
| CORS | Dikonfigurasi dari `.env`, default `*` |
| IP logging | Setiap login dan aktivitas penting dicatat IP |

---

## 📡 Cara Menjalankan Backend

```bash
cd backend/api_pddikti_scrapping

# Buat file .env (isi dengan nilai production)
cp .env.example .env

# Install dependencies
pip install -r requirements.txt

# Jalankan server
uvicorn main:app --host 0.0.0.0 --port 8000

# Untuk development (auto-reload saat file berubah):
uvicorn main:app --host 0.0.0.0 --port 8000 --reload
```

**Akses dokumentasi API otomatis (Swagger UI):**
```
http://localhost:8000/docs
```

---

*Dokumen ini dibuat pada 18 April 2026 dan mencerminkan kondisi kode saat ini.*
