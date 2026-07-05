# 🚫 TikTok DNS Blocker untuk Armbian STB

Blokir akses TikTok di seluruh jaringan WiFi rumah Anda menggunakan DNS blocker yang berjalan di STB Armbian.

## Apa Ini?

Proyek ini mengubah STB Armbian (Set-Top Box) menjadi server DNS yang memblokir semua domain TikTok dan infrastruktur terkaitnya. Cukup arahkan DNS router ke IP STB, dan semua perangkat di jaringan WiFi tidak akan bisa mengakses TikTok.

### Yang Diblokir:
- TikTok (tiktok.com dan semua subdomain)
- TikTok API & CDN (tiktokv.com, tiktokcdn.com, bytecdn.com, dll)
- ByteDance infrastructure (bytedance.com, byteoversea.com, dll)
- Musical.ly (musical.ly, muscdn.com)
- Domain terkait lainnya (**219 domain** total)

## Persyaratan

- STB dengan Armbian/Debian yang sudah terinstall
- Akses SSH ke STB (atau terminal langsung)
- Router WiFi yang bisa dikustomisasi DNS-nya

## Instalasi

### Cara 1: One-Liner (Paling Mudah)

```bash
curl -sSL https://raw.githubusercontent.com/EkoSaputro14/tiktok-dns-blocker/main/install.sh | bash
```

### Cara 2: Manual

```bash
# 1. Clone repository
git clone https://github.com/EkoSaputro14/tiktok-dns-blocker.git
cd tiktok-dns-blocker

# 2. Jalankan installer
sudo bash install.sh
```

Setelah instalasi, script akan menampilkan IP address STB Anda. Catat IP tersebut untuk konfigurasi router.

## Konfigurasi Router

Setelah instalasi, arahkan DNS router ke IP STB:

### ⚠️ PENTING: Jangan Set Secondary DNS!

**Kesalahan paling umum:** setting secondary DNS ke `8.8.8.8` atau `1.1.1.1`.
Kalau secondary DNS ada, perangkat bisa langsung lari ke DNS publik dan **membypass blokir!**

**Yang benar:**
- **Primary DNS** = IP STB (contoh: `192.168.1.100`)
- **Secondary DNS** = Kosong ATUHULAH IP STB yang sama
- Jika router wajib isi 2 DNS, isi keduanya dengan IP STB

### Cara A: Ubah DNS di Router (Semua Perangkat Terblokir)

1. Buka halaman admin router (biasanya `192.168.1.1` atau `192.168.0.1`)
2. Cari pengaturan **DHCP** atau **Network Settings**
3. Ubah **Primary DNS** ke IP STB (contoh: `192.168.1.100`)
4. **Secondary DNS** = Kosong atau isi dengan IP STB yang sama
5. Simpan dan restart router
6. **Restart WiFi di semua perangkat** (matikan nyalakan WiFi)

### Cara B: Ubah DNS di Perangkat Tertentu

**Android:**
1. Settings → Network & Internet → Private DNS
2. Masukkan hostname atau IP STB

**iPhone/iPad:**
1. Settings → WiFi → tap (i) pada jaringan
2. Configure DNS → Manual
3. Masukkan IP STB

**Windows:**
1. Control Panel → Network → Adapter Settings
2. Klik kanan koneksi → Properties
3. IPv4 → Properties → Use the following DNS server
4. Masukkan IP STB

**Linux:**
```bash
# Edit /etc/resolv.conf
echo "nameserver IP_STB_ANDA" | sudo tee /etc/resolv.conf
```

## Testing

Setelah konfigurasi DNS, test apakah TikTok sudah terblokir:

```bash
# Test dari komputer/HP yang DNS-nya diarahkan ke STB
nslookup tiktok.com
# Harusnya: ** server can't find tiktok.com: NXDOMAIN

# Atau coba buka tiktok.com di browser
# Harusnya: halaman tidak bisa diakses
```

Test dari STB langsung:
```bash
# Cek status dnsmasq
sudo systemctl status dnsmasq

# Lihat log query DNS
sudo tail -f /var/log/dnsmasq.log

# Test blokir
nslookup tiktok.com 127.0.0.1
```

## Manajemen

### Gunakan Script Manajemen

```bash
sudo bash manage.sh
```

Menu yang tersedia:
- Cek status dnsmasq
- Lihat log DNS terakhir
- Tambah domain untuk diblokir
- Nonaktifkan/aktifkan sementara blocking

### Update Blocklist

Blocklist diperbarui otomatis setiap hari jam 2 pagi via cron. Untuk update manual:

```bash
sudo bash /opt/tiktok-dns-blocker/update-blocklist.sh
```

### Tambah Domain Manual

Edit file blocklist:
```bash
sudo nano /etc/dnsmasq.d/tiktok-blocklist.conf

# Tambah baris baru dengan format:
# address=/domainbaru.com/#
# local=/domainbaru.com/

# Restart dnsmasq
sudo systemctl restart dnsmasq
```

## Uninstall

Untuk menghapus semua konfigurasi dan mengembalikan DNS ke semula:

```bash
sudo bash uninstall.sh
```

Atau jika sudah terinstall:
```bash
sudo bash /opt/tiktok-dns-blocker/uninstall.sh
```

## Troubleshooting

### TikTok masih bisa diakses?

**Cek satu-satu:**

1. **Flush DNS cache di perangkat:**
   - Windows: `ipconfig /flushdns`
   - Mac: `sudo dscacheutil -flushcache`
   - Android/iPhone: matikan nyalakan WiFi (atau airplane mode on/off)

2. **Pastikan DNS perangkat benar-benar mengarah ke IP STB:**
   ```bash
   # Di Windows/Mac/Linux, cek DNS yang dipakai:
   nslookup tiktok.com
   # Server harus menunjukkan IP STB, bukan 8.8.8.8
   ```

3. **⚠️ Matikan DNS over HTTPS (DoH) di browser:**
   - **Chrome:** Settings → Privacy → Security → Use secure DNS → **OFF**
   - **Firefox:** Settings → Privacy → DNS over HTTPS → **OFF**
   - **Edge:** Settings → Privacy → Use secure DNS → **OFF**
   - DoH **membypass DNS lokal** — ini penyebab paling umum!

4. **⚠️ Matikan Private DNS di Android:**
   - Settings → Network → Private DNS → **Off**
   - Private DNS (DoT) juga membypass DNS lokal

5. **⚠️ Cek secondary DNS di router:**
   - Pastikan tidak ada secondary DNS selain IP STB
   - Kalau router wajib isi 2, isi keduanya IP STB

6. **VPN aktif?** VPN membypass DNS blocker. Matikan VPN dulu.

7. **TikTok app pakai IP langsung?** Beberapa app cache IP.
   - Clear cache app TikTok
   - Uninstall + reinstall TikTok

### dnsmasq tidak jalan?
```bash
# Cek status
sudo systemctl status dnsmasq

# Cek log error
sudo journalctl -u dnsmasq -n 50

# Restart
sudo systemctl restart dnsmasq

# Cek apakah port 53 sudah dipakai
sudo ss -tlnp | grep :53
```

### Port 53 sudah dipakai?
```bash
# Cek siapa yang pakai port 53
sudo ss -tlnp | grep :53

# Jika systemd-resolved, matikan:
sudo systemctl stop systemd-resolved
sudo systemctl disable systemd-resolved
```

## File Struktur

```
tiktok-dns-blocker/
├── README.md              # Dokumentasi ini
├── install.sh             # Script instalasi
├── uninstall.sh           # Script uninstall
├── manage.sh              # Script manajemen
├── dnsmasq.conf           # Konfigurasi dnsmasq
├── tiktok-blocklist.conf  # Daftar domain TikTok yang diblokir
├── update-blocklist.sh    # Script update blocklist
└── .gitignore
```

## Lisensi

MIT License - Silakan digunakan dan dimodifikasi sesuai kebutuhan.

## Kontribusi

Pull request diterima! Jika menemukan domain TikTok baru yang belum terblokir, silakan tambahkan.
