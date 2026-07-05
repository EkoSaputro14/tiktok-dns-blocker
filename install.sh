#!/bin/bash
# =============================================================================
# TikTok DNS Blocker - Script Instalasi
# =============================================================================
# Script ini menginstall dnsmasq sebagai DNS blocker untuk TikTok
# pada STB Armbian/Debian. Jalankan dengan: sudo bash install.sh
# Atau via curl: curl -sSL https://raw.githubusercontent.com/EkoSaputro14/tiktok-dns-blocker/main/install.sh | bash
# =============================================================================

set -e

# Warna untuk output
MERAH='\033[0;31m'
HIJAU='\033[0;32m'
KUNING='\033[1;33m'
BIRU='\033[0;34m'
RESET='\033[0m'

# URL repository
REPO_URL="https://raw.githubusercontent.com/EkoSaputro14/tiktok-dns-blocker/main"
INSTALL_DIR="/opt/tiktok-dns-blocker"

# =============================================================================
# Fungsi utilitas
# =============================================================================

# Cetak pesan dengan warna
info() { echo -e "${BIRU}[INFO]${RESET} $1"; }
sukses() { echo -e "${HIJAU}[OK]${RESET} $1"; }
peringatan() { echo -e "${KUNING}[PERINGATAN]${RESET} $1"; }
gagal() { echo -e "${MERAH}[ERROR]${RESET} $1"; exit 1; }

# =============================================================================
# 1. Cek apakah dijalankan sebagai root
# =============================================================================
if [[ $EUID -ne 0 ]]; then
    gagal "Script ini harus dijalankan dengan sudo atau sebagai root.\n   Jalankan: sudo bash install.sh"
fi

# =============================================================================
# 2. Deteksi sistem operasi
# =============================================================================
info "Mendeteksi sistem operasi..."

if [ -f /etc/os-release ]; then
    . /etc/os-release
    OS_NAME="$ID"
    OS_VERSION="$VERSION_ID"
else
    gagal "Tidak bisa mendeteksi sistem operasi. Pastikan menjalankan Armbian/Debian."
fi

# Cek apakah Debian-based
case "$OS_NAME" in
    armbian|debian|ubuntu|raspbian)
        sukses "Terdeteksi: $PRETTY_NAME"
        ;;
    *)
        peringatan "Sistem operasi '$OS_NAME' belum teruji. Melanjutkan instalasi..."
        ;;
esac

# =============================================================================
# 3. Update package manager
# =============================================================================
info "Memperbarui daftar paket..."
apt-get update -qq || gagal "Gagal menjalankan apt-get update"

# =============================================================================
# 4. Install dependensi
# =============================================================================
info "Menginstall dnsmasq dan dependensi..."

apt-get install -y -qq \
    dnsmasq \
    resolvconf \
    curl \
    wget \
    dnsutils \
    || gagal "Gagal menginstall paket yang diperlukan"

sukses "Paket berhasil diinstall"

# =============================================================================
# 5. Backup konfigurasi lama (jika ada)
# =============================================================================
info "Backup konfigurasi lama..."

TIMESTAMP=$(date +%Y%m%d_%H%M%S)

if [ -f /etc/dnsmasq.conf ]; then
    cp /etc/dnsmasq.conf "/etc/dnsmasq.conf.backup.$TIMESTAMP"
    sukses "Backup dnsmasq.conf → dnsmasq.conf.backup.$TIMESTAMP"
fi

if [ -d /etc/dnsmasq.d ]; then
    if [ "$(ls -A /etc/dnsmasq.d 2>/dev/null)" ]; then
        tar czf "/etc/dnsmasq.d.backup.$TIMESTAMP.tar.gz" /etc/dnsmasq.d/ 2>/dev/null
        sukses "Backup dnsmasq.d/ → dnsmasq.d.backup.$TIMESTAMP.tar.gz"
    fi
fi

# =============================================================================
# 6. Buat direktori instalasi dan download file
# =============================================================================
info "Mengunduh file konfigurasi dari repository..."

mkdir -p "$INSTALL_DIR"
mkdir -p /etc/dnsmasq.d

# Download semua file yang diperlukan
FILE_LIST=(
    "dnsmasq.conf"
    "tiktok-blocklist.conf"
    "update-blocklist.sh"
    "uninstall.sh"
    "manage.sh"
)

for file in "${FILE_LIST[@]}"; do
    info "  Mengunduh $file..."
    curl -sSL "$REPO_URL/$file" -o "$INSTALL_DIR/$file" || gagal "Gagal mengunduh $file"
done

sukses "Semua file berhasil diunduh ke $INSTALL_DIR"

# =============================================================================
# 7. Install konfigurasi dnsmasq
# =============================================================================
info "Menginstall konfigurasi dnsmasq..."

# Salin konfigurasi utama dnsmasq
cp "$INSTALL_DIR/dnsmasq.conf" /etc/dnsmasq.conf
sukses "Konfigurasi dnsmasq.conf terinstall"

# Salin blocklist TikTok
cp "$INSTALL_DIR/tiktok-blocklist.conf" /etc/dnsmasq.d/tiktok-blocklist.conf
sukses "Blocklist TikTok terinstall di /etc/dnsmasq.d/"

# =============================================================================
# 8. Matikan systemd-resolved jika ada (konflik port 53)
# =============================================================================
if systemctl is-active --quiet systemd-resolved 2>/dev/null; then
    info "Mematikan systemd-resolved (konflik port 53)..."
    systemctl stop systemd-resolved
    systemctl disable systemd-resolved
    
    # Set DNS langsung ke upstream
    echo "nameserver 1.1.1.1" > /etc/resolv.conf
    echo "nameserver 8.8.8.8" >> /etc/resolv.conf
    
    sukses "systemd-resolved dimatikan"
fi

# =============================================================================
# 9. Set permission dan buat executable
# =============================================================================
info "Mengatur permission file..."

chmod 644 /etc/dnsmasq.conf
chmod 644 /etc/dnsmasq.d/tiktok-blocklist.conf
chmod +x "$INSTALL_DIR/update-blocklist.sh"
chmod +x "$INSTALL_DIR/uninstall.sh"
chmod +x "$INSTALL_DIR/manage.sh"

sukses "Permission berhasil diatur"

# =============================================================================
# 10. Restart dan aktifkan dnsmasq
# =============================================================================
info "Memulai layanan dnsmasq..."

# Validasi konfigurasi sebelum restart
if ! dnsmasq --test 2>/dev/null; then
    peringatan "Validasi konfigurasi dnsmasq gagal, mencoba memperbaiki..."
    # Hapus opsi yang mungkin tidak didukung versi lama
    sed -i '/^log-queries$/d' /etc/dnsmasq.conf
    dnsmasq --test 2>/dev/null || gagal "Konfigurasi dnsmasq tidak valid"
fi

systemctl enable dnsmasq
systemctl restart dnsmasq

if systemctl is-active --quiet dnsmasq; then
    sukses "dnsmasq berjalan dan aktif"
else
    gagal "dnsmasq gagal dimulai. Cek: journalctl -u dnsmasq"
fi

# =============================================================================
# 11. Setup cron untuk update blocklist harian
# =============================================================================
info "Mengatur cron job untuk update blocklist harian..."

CRON_CMD="0 2 * * * $INSTALL_DIR/update-blocklist.sh >> /var/log/tiktok-blocklist-update.log 2>&1"

# Hapus cron lama jika ada (hindari duplikasi)
(crontab -l 2>/dev/null | grep -v "update-blocklist.sh"; echo "$CRON_CMD") | crontab -

sukses "Cron job terpasang: update blocklist setiap jam 02:00"

# =============================================================================
# 12. Buat symlink untuk kemudahan akses
# =============================================================================
ln -sf "$INSTALL_DIR/manage.sh" /usr/local/bin/tiktok-manage
sukses "Command 'tiktok-manage' tersedia"

# =============================================================================
# 13. Tampilkan informasi akhir
# =============================================================================

# Dapatkan IP address STB
STB_IP=$(hostname -I | awk '{print $1}')
if [ -z "$STB_IP" ]; then
    STB_IP=$(ip -4 addr show | grep -oP '(?<=inet\s)\d+(\.\d+){3}' | grep -v '127.0.0.1' | head -1)
fi

echo ""
echo "============================================================"
echo -e "${HIJAU}  ✅ INSTALASI BERHASIL!${RESET}"
echo "============================================================"
echo ""
echo -e "  ${BIRU}IP Address STB:${RESET}  ${KUNING}$STB_IP${RESET}"
echo ""
echo -e "  ${BIRU}Yang perlu Anda lakukan:${RESET}"
echo -e "  Ubah DNS di router/perangkat ke: ${KUNING}$STB_IP${RESET}"
echo ""
echo -e "  ${BIRU}Cara ubah DNS di Router:${RESET}"
echo "  1. Buka halaman admin router (192.168.1.1)"
echo "  2. Cari pengaturan DHCP / DNS"
echo "  3. Set Primary DNS = $STB_IP"
echo "  4. Secondary DNS = KOSONG atau $STB_IP (JANGAN 8.8.8.8!)"
echo "  5. Simpan dan restart router"
echo "  6. Restart WiFi di semua perangkat"
echo ""
echo -e "  ${BIRU}Command berguna:${RESET}"
echo "  tiktok-manage          - Buka menu manajemen"
echo "  tiktok-manage status   - Cek status dnsmasq"
echo "  tiktok-manage log      - Lihat log DNS"
echo ""
echo -e "  ${BIRU}File instalasi:${RESET}   $INSTALL_DIR"
echo -e "  ${BIRU}Blocklist:${RESET}        /etc/dnsmasq.d/tiktok-blocklist.conf"
echo -e "  ${BIRU}Log DNS:${RESET}          /var/log/dnsmasq.log"
echo ""
echo "============================================================"
echo -e "  ${KUNING}Test: dig @$STB_IP tiktok.com${RESET}"
echo -e "  ${KUNING}Hasil: status: NXDOMAIN = TikTok sudah terblokir!${RESET}"
echo -e "  ${KUNING}Atau:  nslookup tiktok.com $STB_IP${RESET}"
echo -e "  ${KUNING}Hasil: can't find / Non-existent domain = BLOKIR AKTIF!${RESET}"
echo "============================================================"
echo ""
