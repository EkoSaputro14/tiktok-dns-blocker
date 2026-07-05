#!/bin/bash
# =============================================================================
# TikTok DNS Blocker - Script Uninstall
# =============================================================================
# Script ini menghapus semua konfigurasi TikTok DNS Blocker
# dan mengembalikan DNS ke pengaturan semula.
# Jalankan dengan: sudo bash uninstall.sh
# =============================================================================

set -e

# Warna untuk output
MERAH='\033[0;31m'
HIJAU='\033[0;32m'
KUNING='\033[1;33m'
BIRU='\033[0;34m'
RESET='\033[0m'

# Lokasi instalasi
INSTALL_DIR="/opt/tiktok-dns-blocker"

# =============================================================================
# Fungsi utilitas
# =============================================================================
info() { echo -e "${BIRU}[INFO]${RESET} $1"; }
sukses() { echo -e "${HIJAU}[OK]${RESET} $1"; }
peringatan() { echo -e "${KUNING}[PERINGATAN]${RESET} $1"; }
gagal() { echo -e "${MERAH}[ERROR]${RESET} $1"; exit 1; }

# =============================================================================
# 1. Cek root
# =============================================================================
if [[ $EUID -ne 0 ]]; then
    gagal "Script ini harus dijalankan dengan sudo atau sebagai root."
fi

echo ""
echo "============================================================"
echo -e "${KUNING}  TikTok DNS Blocker - UNINSTALL${RESET}"
echo "============================================================"
echo ""

# =============================================================================
# 2. Konfirmasi dari user (kecuali jika dipaksa)
# =============================================================================
if [[ "$1" != "--force" && "$1" != "-f" ]]; then
    echo -e "${MERAH}PERINGATAN: Ini akan menghapus semua konfigurasi TikTok DNS Blocker!${RESET}"
    echo ""
    read -p "Apakah Anda yakin ingin meng-uninstall? (y/N): " KONFIRMASI
    
    if [[ "$KONFIRMASI" != "y" && "$KONFIRMASI" != "Y" ]]; then
        info "Uninstall dibatalkan."
        exit 0
    fi
fi

# =============================================================================
# 3. Matikan dan disable dnsmasq
# =============================================================================
info "Mematikan dnsmasq..."

if systemctl is-active --quiet dnsmasq 2>/dev/null; then
    systemctl stop dnsmasq
    sukses "dnsmasq dimatikan"
fi

if systemctl is-enabled --quiet dnsmasq 2>/dev/null; then
    systemctl disable dnsmasq
    sukses "dnsmasq dinonaktifkan dari startup"
fi

# =============================================================================
# 4. Hapus file konfigurasi
# =============================================================================
info "Menghapus file konfigurasi..."

# Hapus blocklist
if [ -f /etc/dnsmasq.d/tiktok-blocklist.conf ]; then
    rm -f /etc/dnsmasq.d/tiktok-blocklist.conf
    sukses "Blocklist dihapus dari /etc/dnsmasq.d/"
fi

# Hapus backup blocklist
rm -f /etc/dnsmasq.d/tiktok-blocklist.conf.bak

# =============================================================================
# 5. Pulihkan konfigurasi dnsmasq default (jika ada backup)
# =============================================================================
info "Mencari backup konfigurasi dnsmasq..."

# Cari backup terbaru
BACKUP_FILE=$(ls -t /etc/dnsmasq.conf.backup.* 2>/dev/null | head -1)

if [ -n "$BACKUP_FILE" ]; then
    cp "$BACKUP_FILE" /etc/dnsmasq.conf
    sukses "Konfigurasi dnsmasq dipulihkan dari: $BACKUP_FILE"
else
    # Jika tidak ada backup, hapus konfigurasi kustom
    if [ -f /etc/dnsmasq.conf ]; then
        rm -f /etc/dnsmasq.conf
        peringatan "Tidak ada backup ditemukan. Konfigurasi dnsmasq dihapus."
    fi
fi

# Pulihkan backup dnsmasq.d
BACKUP_DIR=$(ls -t /etc/dnsmasq.d.backup.*.tar.gz 2>/dev/null | head -1)
if [ -n "$BACKUP_DIR" ]; then
    tar xzf "$BACKUP_DIR" -C / 2>/dev/null
    sukses "Direktori dnsmasq.d dipulihkan dari backup"
fi

# =============================================================================
# 6. Hapus cron job
# =============================================================================
info "Menghapus cron job update blocklist..."

if crontab -l 2>/dev/null | grep -q "update-blocklist.sh"; then
    crontab -l 2>/dev/null | grep -v "update-blocklist.sh" | crontab -
    sukses "Cron job dihapus"
else
    info "Cron job tidak ditemukan (mungkin sudah dihapus)"
fi

# =============================================================================
# 7. Hapus symlink
# =============================================================================
info "Menghapus symlink tiktok-manage..."

if [ -L /usr/local/bin/tiktok-manage ]; then
    rm -f /usr/local/bin/tiktok-manage
    sukses "Symlink tiktok-manage dihapus"
fi

# =============================================================================
# 8. Hapus log
# =============================================================================
info "Menghapus file log..."

rm -f /var/log/dnsmasq.log
rm -f /var/log/tiktok-blocklist-update.log
sukses "File log dihapus"

# =============================================================================
# 9. Hapus direktori instalasi (opsional)
# =============================================================================
echo ""
read -p "Hapus juga direktori instalasi ($INSTALL_DIR)? (y/N): " HAPUS_DIR

if [[ "$HAPUS_DIR" == "y" || "$HAPUS_DIR" == "Y" ]]; then
    if [ -d "$INSTALL_DIR" ]; then
        rm -rf "$INSTALL_DIR"
        sukses "Direktori $INSTALL_DIR dihapus"
    fi
else
    info "Direktori $INSTALL_DIR dipertahankan"
fi

# =============================================================================
# 10. Aktifkan kembali systemd-resolved jika perlu
# =============================================================================
if [ -f /lib/systemd/system/systemd-resolved.service ]; then
    info "Mengaktifkan kembali systemd-resolved..."
    systemctl enable systemd-resolved 2>/dev/null || true
    systemctl start systemd-resolved 2>/dev/null || true
    
    # Pulihkan resolv.conf ke symlink default
    if [ ! -L /etc/resolv.conf ]; then
        rm -f /etc/resolv.conf
        ln -s /run/systemd/resolve/stub-resolv.conf /etc/resolv.conf 2>/dev/null || true
    fi
    
    sukses "systemd-resolved diaktifkan kembali"
fi

# =============================================================================
# 11. Selesai
# =============================================================================
echo ""
echo "============================================================"
echo -e "${HIJAU}  ✅ UNINSTALL BERHASIL!${RESET}"
echo "============================================================"
echo ""
echo "  TikTok DNS Blocker telah dihapus."
echo "  DNS sekarang menggunakan pengaturan default sistem."
echo ""
echo "  Jika Anda ingin menginstall ulang:"
echo "  curl -sSL https://raw.githubusercontent.com/EkoSaputro14/tiktok-dns-blocker/main/install.sh | bash"
echo ""
echo "============================================================"
echo ""
