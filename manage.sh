#!/bin/bash
# =============================================================================
# TikTok DNS Blocker - Script Manajemen
# =============================================================================
# Script ini menyediakan menu untuk mengelola TikTok DNS Blocker.
# Jalankan dengan: sudo bash manage.sh
# Atau: tiktok-manage (jika sudah diinstall)
# =============================================================================

set -e

# Warna untuk output
MERAH='\033[0;31m'
HIJAU='\033[0;32m'
KUNING='\033[1;33m'
BIRU='\033[0;34m'
CYAN='\033[0;36m'
RESET='\033[0m'

# Konfigurasi
BLOCKLIST_CONF="/etc/dnsmasq.d/tiktok-blocklist.conf"
LOG_FILE="/var/log/dnsmasq.log"
INSTALL_DIR="/opt/tiktok-dns-blocker"

# =============================================================================
# Fungsi utilitas
# =============================================================================
info() { echo -e "${BIRU}[INFO]${RESET} $1"; }
sukses() { echo -e "${HIJAU}[OK]${RESET} $1"; }
peringatan() { echo -e "${KUNING}[PERINGATAN]${RESET} $1"; }
gagal() { echo -e "${MERAH}[ERROR]${RESET} $1"; }

# Cek root
cek_root() {
    if [[ $EUID -ne 0 ]]; then
        gagal "Script ini harus dijalankan dengan sudo."
        exit 1
    fi
}

# =============================================================================
# Fungsi: Tampilkan status dnsmasq
# =============================================================================
tampilkan_status() {
    echo ""
    echo -e "${CYAN}========================================${RESET}"
    echo -e "${CYAN}  STATUS DNSMASQ${RESET}"
    echo -e "${CYAN}========================================${RESET}"
    echo ""
    
    # Status service
    if systemctl is-active --quiet dnsmasq 2>/dev/null; then
        echo -e "  Status:        ${HIJAU}● AKTIF${RESET}"
    else
        echo -e "  Status:        ${MERAH}● TIDAK AKTIF${RESET}"
    fi
    
    # Uptime
    UPTIME=$(systemctl show dnsmasq --property=ActiveEnterTimestamp 2>/dev/null | cut -d= -f2)
    if [ -n "$UPTIME" ]; then
        echo -e "  Berjalan sejak: $UPTIME"
    fi
    
    # Jumlah domain diblokir
    if [ -f "$BLOCKLIST_CONF" ]; then
        JUMLAH=$(grep -c "^address=" "$BLOCKLIST_CONF" 2>/dev/null || echo "0")
        echo -e "  Domain diblokir: ${KUNING}$JUMLAH${RESET}"
    else
        echo -e "  Domain diblokir: ${MERAH}Blocklist tidak ditemukan${RESET}"
    fi
    
    # IP Address STB
    STB_IP=$(hostname -I | awk '{print $1}')
    echo -e "  IP STB:        ${KUNING}$STB_IP${RESET}"
    
    # Port
    echo -e "  Port DNS:      53"
    
    # Log file size
    if [ -f "$LOG_FILE" ]; then
        LOG_SIZE=$(du -h "$LOG_FILE" 2>/dev/null | cut -f1)
        echo -e "  Ukuran log:    $LOG_SIZE"
    fi
    
    echo ""
}

# =============================================================================
# Fungsi: Tampilkan log DNS
# =============================================================================
tampilkan_log() {
    echo ""
    echo -e "${CYAN}========================================${RESET}"
    echo -e "${CYAN}  LOG DNS (50 baris terakhir)${RESET}"
    echo -e "${CYAN}========================================${RESET}"
    echo ""
    
    if [ -f "$LOG_FILE" ]; then
        tail -n 50 "$LOG_FILE"
    else
        peringatan "File log tidak ditemukan di $LOG_FILE"
        echo "Pastikan logging aktif di /etc/dnsmasq.conf dengan:"
        echo "  log-queries"
        echo "  log-facility=/var/log/dnsmasq.log"
    fi
    
    echo ""
}

# =============================================================================
# Fungsi: Cek domain apakah diblokir
# =============================================================================
cek_domain() {
    echo ""
    echo -e "${CYAN}========================================${RESET}"
    echo -e "${CYAN}  CEK DOMAIN${RESET}"
    echo -e "${CYAN}========================================${RESET}"
    echo ""
    
    read -p "Masukkan domain yang ingin dicek: " DOMAIN
    
    if [ -z "$DOMAIN" ]; then
        peringatan "Domain tidak boleh kosong"
        return
    fi
    
    echo ""
    
    # Cek di blocklist
    if grep -q "$DOMAIN" "$BLOCKLIST_CONF" 2>/dev/null; then
        echo -e "  $DOMAIN → ${MERAH}DIBLOKIR ✓${RESET}"
    else
        echo -e "  $DOMAIN → ${HIJAU}TIDAK diblokir${RESET}"
    fi
    
    # Test DNS resolution
    echo ""
    info "Testing DNS resolution..."
    
    if command -v nslookup &>/dev/null; then
        RESULT=$(nslookup "$DOMAIN" 127.0.0.1 2>&1)
        if echo "$RESULT" | grep -q "NXDOMAIN\|0.0.0.0"; then
            echo -e "  DNS query → ${MERAH}Terblokir (NXDOMAIN/0.0.0.0)${RESET}"
        else
            echo -e "  DNS query → ${HIJAU}Berhasil di-resolve${RESET}"
        fi
    fi
    
    echo ""
}

# =============================================================================
# Fungsi: Tambah domain ke blocklist
# =============================================================================
tambah_domain() {
    echo ""
    echo -e "${CYAN}========================================${RESET}"
    echo -e "${CYAN}  TAMBAH DOMAIN KE BLOCKLIST${RESET}"
    echo -e "${CYAN}========================================${RESET}"
    echo ""
    
    read -p "Masukkan domain yang ingin diblokir (contoh: example.com): " DOMAIN
    
    if [ -z "$DOMAIN" ]; then
        peringatan "Domain tidak boleh kosong"
        return
    fi
    
    # Cek apakah sudah ada
    if grep -q "$DOMAIN" "$BLOCKLIST_CONF" 2>/dev/null; then
        peringatan "Domain '$DOMAIN' sudah ada di blocklist"
        return
    fi
    
    # Tambahkan ke blocklist
    echo "address=/$DOMAIN/0.0.0.0" >> "$BLOCKLIST_CONF"
    sukses "Domain '$DOMAIN' ditambahkan ke blocklist"
    
    # Restart dnsmasq
    info "Merestart dnsmasq..."
    if systemctl restart dnsmasq; then
        sukses "dnsmasq direstart. Domain '$DOMAIN' sekarang diblokir."
    else
        gagal "Gagal merestart dnsmasq"
    fi
    
    echo ""
}

# =============================================================================
# Fungsi: Nonaktifkan sementara blocking
# =============================================================================
nonaktifkan_blocking() {
    echo ""
    echo -e "${CYAN}========================================${RESET}"
    echo -e "${CYAN}  NONAKTIFKAN BLOCKING SEMENTARA${RESET}"
    echo -e "${CYAN}========================================${RESET}"
    echo ""
    
    if [ ! -f "$BLOCKLIST_CONF" ]; then
        peringatan "Blocklist tidak ditemukan"
        return
    fi
    
    # Rename blocklist agar tidak dibaca dnsmasq
    mv "$BLOCKLIST_CONF" "${BLOCKLIST_CONF}.disabled"
    
    # Restart dnsmasq
    info "Merestart dnsmasq..."
    systemctl restart dnsmasq
    
    sukses "Blocking DINONAKTIFKAN sementara"
    echo ""
    echo "  Untuk mengaktifkan kembali, jalankan:"
    echo "  sudo bash manage.sh"
    echo "  Pilih menu 'Aktifkan blocking'"
    echo ""
}

# =============================================================================
# Fungsi: Aktifkan blocking
# =============================================================================
aktifkan_blocking() {
    echo ""
    echo -e "${CYAN}========================================${RESET}"
    echo -e "${CYAN}  AKTIFKAN BLOCKING${RESET}"
    echo -e "${CYAN}========================================${RESET}"
    echo ""
    
    if [ -f "${BLOCKLIST_CONF}.disabled" ]; then
        # Kembalikan blocklist
        mv "${BLOCKLIST_CONF}.disabled" "$BLOCKLIST_CONF"
        
        # Restart dnsmasq
        info "Merestart dnsmasq..."
        systemctl restart dnsmasq
        
        sukses "Blocking DIAKTIFKAN kembali"
    elif [ -f "$BLOCKLIST_CONF" ]; then
        info "Blocking sudah aktif"
    else
        peringatan "Blocklist tidak ditemukan. Jalankan update blocklist."
    fi
    
    echo ""
}

# =============================================================================
# Fungsi: Restart dnsmasq
# =============================================================================
restart_dnsmasq() {
    echo ""
    info "Merestart dnsmasq..."
    
    if systemctl restart dnsmasq; then
        if systemctl is-active --quiet dnsmasq; then
            sukses "dnsmasq berhasil direstart"
        else
            gagal "dnsmasq tidak berjalan setelah restart"
        fi
    else
        gagal "Gagal merestart dnsmasq"
    fi
    
    echo ""
}

# =============================================================================
# Fungsi: Update blocklist manual
# =============================================================================
update_blocklist() {
    echo ""
    info "Menjalankan update blocklist..."
    echo ""
    
    if [ -f "$INSTALL_DIR/update-blocklist.sh" ]; then
        bash "$INSTALL_DIR/update-blocklist.sh"
    else
        gagal "Script update-blocklist.sh tidak ditemukan"
    fi
    
    echo ""
}

# =============================================================================
# Fungsi: Tampilkan menu utama
# =============================================================================
tampilkan_menu() {
    echo ""
    echo -e "${CYAN}╔══════════════════════════════════════════╗${RESET}"
    echo -e "${CYAN}║   🚫 TikTok DNS Blocker - Manajemen    ║${RESET}"
    echo -e "${CYAN}╠══════════════════════════════════════════╣${RESET}"
    echo -e "${CYAN}║${RESET}                                          ${CYAN}║${RESET}"
    echo -e "${CYAN}║${RESET}  ${KUNING}1${RESET}. Tampilkan status dnsmasq           ${CYAN}║${RESET}"
    echo -e "${CYAN}║${RESET}  ${KUNING}2${RESET}. Lihat log DNS (50 baris terakhir)  ${CYAN}║${RESET}"
    echo -e "${CYAN}║${RESET}  ${KUNING}3${RESET}. Cek apakah domain diblokir         ${CYAN}║${RESET}"
    echo -e "${CYAN}║${RESET}  ${KUNING}4${RESET}. Tambah domain ke blocklist          ${CYAN}║${RESET}"
    echo -e "${CYAN}║${RESET}  ${KUNING}5${RESET}. Nonaktifkan blocking sementara      ${CYAN}║${RESET}"
    echo -e "${CYAN}║${RESET}  ${KUNING}6${RESET}. Aktifkan blocking                   ${CYAN}║${RESET}"
    echo -e "${CYAN}║${RESET}  ${KUNING}7${RESET}. Restart dnsmasq                     ${CYAN}║${RESET}"
    echo -e "${CYAN}║${RESET}  ${KUNING}8${RESET}. Update blocklist dari GitHub        ${CYAN}║${RESET}"
    echo -e "${CYAN}║${RESET}  ${KUNING}0${RESET}. Keluar                              ${CYAN}║${RESET}"
    echo -e "${CYAN}║${RESET}                                          ${CYAN}║${RESET}"
    echo -e "${CYAN}╚══════════════════════════════════════════╝${RESET}"
    echo ""
}

# =============================================================================
# MAIN: Loop menu utama
# =============================================================================
cek_root

while true; do
    tampilkan_menu
    read -p "Pilih menu [0-8]: " PILIHAN
    
    case "$PILIHAN" in
        1) tampilkan_status ;;
        2) tampilkan_log ;;
        3) cek_domain ;;
        4) tambah_domain ;;
        5) nonaktifkan_blocking ;;
        6) aktifkan_blocking ;;
        7) restart_dnsmasq ;;
        8) update_blocklist ;;
        0)
            echo ""
            info "Sampai jumpa! 👋"
            echo ""
            exit 0
            ;;
        *)
            peringatan "Pilihan tidak valid. Silakan pilih 0-8."
            ;;
    esac
done
