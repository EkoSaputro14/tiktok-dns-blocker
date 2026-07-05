#!/bin/bash
# =============================================================================
# TikTok DNS Blocker - Script Update Blocklist
# =============================================================================
# Script ini memperbarui daftar domain TikTok yang diblokir.
# Dijalankan otomatis via cron setiap hari jam 02:00.
# Bisa juga dijalankan manual: sudo bash update-blocklist.sh
# =============================================================================

set -e

# Konfigurasi
INSTALL_DIR="/opt/tiktok-dns-blocker"
BLOCKLIST_CONF="/etc/dnsmasq.d/tiktok-blocklist.conf"
BLOCKLIST_BACKUP="/etc/dnsmasq.d/tiktok-blocklist.conf.bak"
REPO_BLOCKLIST="https://raw.githubusercontent.com/EkoSaputro14/tiktok-dns-blocker/main/tiktok-blocklist.conf"
LOG_FILE="/var/log/tiktok-blocklist-update.log"
TEMP_FILE="/tmp/tiktok-blocklist-new.conf"

# Warna (hanya untuk terminal, bukan log)
if [ -t 1 ]; then
    HIJAU='\033[0;32m'
    KUNING='\033[1;33m'
    MERAH='\033[0;31m'
    RESET='\033[033[0m'
else
    HIJAU=''
    KUNING=''
    MERAH=''
    RESET=''
fi

# =============================================================================
# Fungsi logging
# =============================================================================
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

# =============================================================================
# 1. Cek apakah dijalankan sebagai root
# =============================================================================
if [[ $EUID -ne 0 ]]; then
    echo "Script ini harus dijalankan dengan sudo: sudo bash update-blocklist.sh"
    exit 1
fi

log "=== Mulai update blocklist TikTok ==="

# =============================================================================
# 2. Backup blocklist saat ini
# =============================================================================
if [ -f "$BLOCKLIST_CONF" ]; then
    cp "$BLOCKLIST_CONF" "$BLOCKLIST_BACKUP"
    log "Backup blocklist lama berhasil"
fi

# =============================================================================
# 3. Download blocklist terbaru dari repository
# =============================================================================
log "Mengunduh blocklist terbaru dari GitHub..."

if curl -sSL --connect-timeout 15 --max-time 60 "$REPO_BLOCKLIST" -o "$TEMP_FILE"; then
    # Verifikasi file yang didownload tidak kosong
    if [ -s "$TEMP_FILE" ]; then
        # Hitung jumlah entry
        ENTRY_COUNT=$(grep -c "^address=" "$TEMP_FILE" || echo "0")
        
        if [ "$ENTRY_COUNT" -gt 50 ]; then
            log "Download berhasil: $ENTRY_COUNT domain ditemukan"
            
            # Salin file baru ke lokasi resmi
            cp "$TEMP_FILE" "$BLOCKLIST_CONF"
            chmod 644 "$BLOCKLIST_CONF"
            log "Blocklist berhasil diperbarui"
        else
            log "PERINGATAN: File download hanya berisi $ENTRY_COUNT entry (terlalu sedikit). Menggunakan blocklist lama."
        fi
    else
        log "PERINGATAN: File download kosong. Menggunakan blocklist lama."
    fi
else
    log "ERROR: Gagal mengunduh blocklist dari GitHub. Menggunakan blocklist lama."
    
    # Pulihkan backup jika ada
    if [ -f "$BLOCKLIST_BACKUP" ]; then
        cp "$BLOCKLIST_BACKUP" "$BLOCKLIST_CONF"
        log "Blocklist lama dipulihkan dari backup"
    fi
fi

# =============================================================================
# 4. Restart dnsmasq untuk menerapkan perubahan
# =============================================================================
log "Merestart dnsmasq..."

if systemctl restart dnsmasq; then
    if systemctl is-active --quiet dnsmasq; then
        log "dnsmasq berhasil direstart"
    else
        log "ERROR: dnsmasq tidak berjalan setelah restart!"
        
        # Pulihkan backup dan restart lagi
        if [ -f "$BLOCKLIST_BACKUP" ]; then
            cp "$BLOCKLIST_BACKUP" "$BLOCKLIST_CONF"
            systemctl restart dnsmasq
            log "Blocklist lama dipulihkan, dnsmasq direstart"
        fi
    fi
else
    log "ERROR: Gagal merestart dnsmasq"
fi

# =============================================================================
# 5. Bersihkan file temporary
# =============================================================================
rm -f "$TEMP_FILE"

# =============================================================================
# 6. Selesai
# =============================================================================
log "=== Update blocklist selesai ==="
log ""

exit 0
