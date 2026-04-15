# Analisis Perbedaan Hasil Scraping (6500 vs 6484)

Tanggal analisis: 12 April 2026

## Ringkasan (jawaban paling penting)
Perbedaan **6500** (web `pddikti-scrapping-web.vercel.app`) vs **6484** (web `pddikti-scrapping-web-v2.vercel.app`) **bukan “satu scraper yang sama tapi hasilnya beda”**.

Dua web tersebut **memanggil backend/API yang berbeda**, sehingga besar kemungkinan:

1. **Database yang dipakai juga berbeda** (atau setidaknya state datanya berbeda).
2. **Kode backend + scraper berbeda** (terlihat dari perbedaan path endpoint `/api/...` vs `/api_v2/...`).
3. “Total dosen” yang tampil adalah **jumlah row di tabel `dosen`** pada database backend masing-masing, bukan hitungan realtime langsung dari PDDikti.

Karena backend + DB berbeda, maka total hasil scraping wajar berbeda walaupun UI tampak mirip.

---

## Bukti objektif: kedua web menunjuk backend yang berbeda
Dari ekstraksi string URL yang tertanam di `main.dart.js` (bundle Flutter web):

### Web 1 (total 6500)
Memanggil backend:

- Base URL: `https://api-pddikti-scrapping.widiyanto.web.id`
- Endpoint format: `.../api/...`
  - contoh: `https://api-pddikti-scrapping.widiyanto.web.id/api/stats`
  - contoh: `https://api-pddikti-scrapping.widiyanto.web.id/api/dosen`

### Web 2 / v2 (total 6484)
Memanggil backend:

- Base URL: `https://api-v2-pddikti.widiyanto.web.id`
- Endpoint format: `.../api_v2/...`
  - contoh: `https://api-v2-pddikti.widiyanto.web.id/api_v2/stats`
  - contoh: `https://api-v2-pddikti.widiyanto.web.id/api_v2/dosen`

Implikasinya: **dua dataset yang ditampilkan berasal dari dua backend yang berbeda**.

---

## Observasi dari screenshot UI
1. Total dosen:
   - Web 1: **6500**
   - Web 2 (v2): **6484**
   - Selisih: **16**

2. Total perguruan tinggi:
   - Web 1: **264**
   - Web 2 (v2): **263**
   - Selisih: **1 PT**

3. Status aktivitas (dari bar chart):
   - Selisih terlihat terutama di:
     - **Aktif**: 6302 (web 1) vs 6288 (v2) → selisih **14**
     - **Tugas Belajar**: 122 (web 1) vs 120 (v2) → selisih **2**
   - Total selisih status = 14 + 2 = **16** (konsisten dengan selisih total dosen)

4. “Scrape terakhir” di dua web berbeda hari (web 1 terlihat 12/4/2026, v2 11/4/2026). Ini mendukung hipotesis bahwa:
   - Dataset PDDikti memang bisa berubah antar hari, **atau**
   - Masing-masing backend menjalankan scraping pada waktu berbeda dengan konfigurasi berbeda.

Catatan: jumlah pada grafik status tidak selalu sama persis dengan total dosen karena query statistik biasanya mengabaikan `NULL`/string kosong untuk `status_aktivitas`.

---

## Cara backend menghitung “total dosen” (bukan dari PDDikti langsung)
Pada backend v2, total dosen berasal dari query database:

- `SELECT COUNT(*) FROM dosen;`

Dan statistik lain juga berasal dari agregasi di DB.

Artinya:
- Kalau DB v1 berisi 6500 row → UI menampilkan 6500.
- Kalau DB v2 berisi 6484 row → UI menampilkan 6484.

Jadi perbedaan utama adalah **isi DB** (yang ditentukan oleh proses scraping dan/atau riwayat data sebelumnya).

---

## Titik-titik teknis yang paling mungkin menyebabkan selisih 16 data
Berikut faktor yang secara teknis *bisa* menghasilkan selisih kecil seperti 16 record.

### 1) Backend/DB yang berbeda (penyebab paling dominan)
Karena API host beda, hampir pasti:
- `.env` backend beda (`DB_NAME` / host / user) → dataset beda.
- Ada backend yang sudah lebih sering/lebih baru scrape.
- Ada backend yang pernah `purge`, backend lain belum.

Ini saja sudah cukup untuk menjelaskan kenapa total tidak sama.

### 2) Satu PT “hilang” di v2 → sangat cocok dengan pola selisih
Selisih **PT = 1** dan **dosen = 16** cocok dengan skenario:
- Ada **1 perguruan tinggi** yang di web 1 masuk, tetapi di v2 tidak terscrape/tersimpan.
- PT tersebut memiliki total dosen sekitar **16** (14 aktif + 2 tugas belajar).

Penyebab paling umum PT bisa “hilang”:
- **Prodi target untuk PT tersebut gagal ter-resolve** (STEP 1) karena hasil pencarian prodi di API PDDikti berubah, atau variasi nama PT/prodi tidak ter-handle.
- **Daftar prodi target berbeda** antar backend (file target list v1 vs v2 tidak sama).

### 3) Perbedaan aturan deduplikasi
Di backend v2 (berdasarkan audit `services/scraper.py`):

- Deduplikasi global dilakukan saat STEP 2.
- Key utama: `nidn` bila ada.
- Fallback bila `nidn` kosong: kombinasi `nama + PT`.

Kalau backend v1 memakai dedupe yang lebih longgar (misalnya hanya `nidn` tanpa fallback `nama+PT`), maka:
- v1 bisa menyimpan lebih banyak record (termasuk entri tanpa NIDN yang “terlihat unik”),
- v2 bisa menganggap sebagian sebagai duplikat dan men-skip.

Selisih 16 sangat masuk akal kalau ada sejumlah entri tanpa NIDN yang bentrok (nama sama pada PT yang sama).

### 4) Perbedaan window semester yang di-scan
STEP 2 mem-fetch dosen per prodi **per semester** dari daftar `DEFAULT_SEMESTERS`.
Kalau v1 memakai daftar semester lebih panjang/beda, maka:
- v1 bisa menemukan dosen yang hanya muncul di semester tertentu,
- v2 tidak.

### 5) Perbedaan robustnes request (timeout/retry) → data “bolong” kecil
Pada v2, jika API PDDikti mengembalikan status >= 400 atau gagal decode JSON, `fetch_api()` mengembalikan `None`.

Jika ada beberapa request yang gagal pada prodi/semester tertentu:
- Dosen dari prodi/semester itu bisa “hilang” tanpa error yang sangat eksplisit.
- Selisih kecil seperti 16 sangat mungkin muncul akibat beberapa call gagal.

---

## Cara memastikan penyebab pastinya (langkah verifikasi yang konkret)
Kalau tujuannya **membuktikan** “16 data itu hilang di mana”, lakukan pembandingan berikut.

### A. Bandingkan metadata job scraping terakhir
Di masing-masing backend, lihat `ScrapeJob` terakhir yang `completed` lalu bandingkan:

- `total_prodi` (jumlah target prodi yang diambil)
- `resolved_prodi` (berapa yang berhasil match ke ID prodi PDDikti)
- `total_dosen` sebelum save dan `new_dosen` / `skipped_dosen`

Indikator:
- Jika `resolved_prodi` di v2 lebih kecil → selisih kemungkinan dari STEP 1.
- Jika `skipped_dosen` di v2 jauh lebih besar → selisih kemungkinan dari dedup.

### B. Cari PT yang hilang
Di DB masing-masing, ambil daftar PT:

```sql
SELECT pt.nama, COUNT(*) AS total_dosen
FROM perguruan_tinggi pt
JOIN dosen d ON d.pt_id = pt.id
GROUP BY pt.id
ORDER BY total_dosen ASC;
```

Lalu lakukan diff daftar `pt.nama` antara DB v1 dan DB v2.

### C. Validasi apakah selisih berasal dari dosen tanpa NIDN
Hitung dosen yang `nidn IS NULL`:

```sql
SELECT COUNT(*) FROM dosen WHERE nidn IS NULL;
```

Dan cek potensi bentrok nama+PT:

```sql
SELECT pt_id, UPPER(nama) AS nama_up, COUNT(*) AS c
FROM dosen
WHERE nidn IS NULL
GROUP BY pt_id, UPPER(nama)
HAVING c > 1
ORDER BY c DESC;
```

Kalau di v1 banyak bentrok, sementara v2 dedupe lebih ketat, selisih akan terlihat.

### D. Pastikan daftar `prodi_target_list.json` sama
Bandingkan checksum/commit file target prodi pada dua backend.
Perbedaan 1 PT + 16 dosen bisa hanya karena 1 entry target tidak ada di v2.

---

## Kesimpulan
- Penyebab paling kuat dan berbasis bukti: **dua web menunjuk backend yang berbeda** (`api-pddikti-scrapping` vs `api-v2-pddikti`), sehingga dataset/DB-nya berbeda.
- Pola selisih (**PT -1**, **dosen -16**) sangat konsisten dengan skenario “1 PT tidak ikut terscrape/tersimpan di v2” atau beda daftar target/hasil resolve prodi.
- Selain itu, v2 punya beberapa titik yang wajar menyebabkan selisih kecil: **deduplikasi**, **window semester**, dan **kegagalan request yang di-skip**.

Jika kamu mau, aku bisa bantu menuliskan query/endpoint yang paling cepat untuk mengidentifikasi *PT mana* yang hilang dan *di step mana* 16 dosen tersebut tidak masuk (butuh akses ke DB atau export data dari kedua backend).