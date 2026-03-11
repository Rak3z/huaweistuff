#!/bin/bash
# CIS Hardening Script - Fixed and Improved Version
# This script implements CIS benchmarks for Ubuntu/Debian systems

set -euo pipefail  # Exit on error, undefined variables, and pipe failures

# ============================================================================
# Pre-flight Checks
# ============================================================================

# Check if running as root
if [[ $EUID -ne 0 ]]; then
   echo "ERROR: This script must be run as root or with sudo"
   exit 1
fi

# Determine the actual user (not root)
if [ -n "${SUDO_USER:-}" ]; then
    ACTUAL_USER="$SUDO_USER"
else
    ACTUAL_USER="root"
fi

# Verify at least one user has sudo access before proceeding
if ! getent group sudo | grep -q .; then
    echo "WARNING: No users in sudo group. This may lock you out!"
    read -p "Continue anyway? (yes/no): " confirm
    [[ "$confirm" != "yes" ]] && exit 1
fi

# ============================================================================
# Global Variables
# ============================================================================

LOG_BASE_DIR="/home/$ACTUAL_USER/setup_logs"
LOG_DIR="$LOG_BASE_DIR/hardening_$(date +%Y%m%d_%H%M%S)"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
CURRENT_SECTION=""
BACKUP_DIR="$LOG_BASE_DIR/backups_$TIMESTAMP"

# Create directories
mkdir -p "$LOG_DIR/section_logs"
mkdir -p "$BACKUP_DIR"

# ============================================================================
# Logging Functions
# ============================================================================

start_section() {
    CURRENT_SECTION="$1"
    echo "[$(date '+%H:%M:%S')] Starting SECTION $CURRENT_SECTION" | tee -a "$LOG_DIR/main.log"
    mkdir -p "$LOG_DIR/section_logs/$CURRENT_SECTION"
}

log_success() {
    echo "  [✓] $1" | tee -a "$LOG_DIR/section_logs/$CURRENT_SECTION/success.log"
}

log_error() {
    echo "  [✗] $1" | tee -a "$LOG_DIR/section_logs/$CURRENT_SECTION/error.log"
}

log_warning() {
    echo "  [!] $1" | tee -a "$LOG_DIR/section_logs/$CURRENT_SECTION/warnings.log"
}

run_command() {
    local cmd="$1"
    local desc="$2"
    
    echo "  EXEC: $desc" >> "$LOG_DIR/section_logs/$CURRENT_SECTION/details.log"
    echo "  CMD: $cmd" >> "$LOG_DIR/section_logs/$CURRENT_SECTION/details.log"
    
    # Execute without eval to avoid injection risks
    if bash -c "$cmd" >> "$LOG_DIR/section_logs/$CURRENT_SECTION/details.log" 2>&1; then
        log_success "$desc"
        return 0
    else
        log_error "$desc"
        return 1
    fi
}

# Backup file before modification
backup_file() {
    local file="$1"
    if [ -f "$file" ]; then
        cp -a "$file" "$BACKUP_DIR/$(basename "$file").backup"
        log_success "Backed up $file"
    fi
}

# ============================================================================
# Configuration Management Functions
# ============================================================================

# Add or update a line in a config file (idempotent)
config_set() {
    local file="$1"
    local key="$2"
    local value="$3"
    local delimiter="${4:-=}"
    
    backup_file "$file"
    
    if grep -q "^${key}${delimiter}" "$file" 2>/dev/null; then
        sed -i "s|^${key}${delimiter}.*|${key}${delimiter}${value}|" "$file"
    elif grep -q "^#${key}${delimiter}" "$file" 2>/dev/null; then
        sed -i "s|^#${key}${delimiter}.*|${key}${delimiter}${value}|" "$file"
    else
        echo "${key}${delimiter}${value}" >> "$file"
    fi
}

# Add line to file if it doesn't exist (idempotent)
append_once() {
    local file="$1"
    local line="$2"
    
    if ! grep -qF "$line" "$file" 2>/dev/null; then
        echo "$line" >> "$file"
    fi
}

# ============================================================================
# SECTION 1: Initial Setup
# ============================================================================

start_section "1.1"
run_command "apt purge -y cramfs freevxfs hfs hfsplus overlayfs squashfs udf jffs2 usb-storage 2>/dev/null || true" "1.1.1 Remove unnecessary filesystems"
run_command "systemctl mask autofs 2>/dev/null || true" "1.1.2 Disable autofs service"

start_section "1.2"
run_command "apt update" "1.2.1 Update package lists"
run_command "apt upgrade -y" "1.2.2 Upgrade system packages"
if [ -f /boot/grub/grub.cfg ]; then
    run_command "chown root:root /boot/grub/grub.cfg" "1.2.3 Set grub.cfg ownership"
    run_command "chmod og-rwx /boot/grub/grub.cfg" "1.2.4 Set grub.cfg permissions"
else
    log_warning "GRUB config not found at /boot/grub/grub.cfg"
fi

start_section "1.3"
run_command "apt install -y apparmor-utils apparmor-profiles apparmor-profiles-extra" "1.3.1 Install AppArmor"

# Set AppArmor profiles to complain mode (idempotent)
echo "  Setting AppArmor profiles to complain mode..."
for profile in /etc/apparmor.d/*; do
    if [ -f "$profile" ] && grep -q '^profile ' "$profile" 2>/dev/null; then
        aa-complain "$profile" 2>/dev/null || true
    fi
done
log_success "1.3.2 Set AppArmor profiles to complain mode"

run_command "config_set /etc/sysctl.d/60-aslr.conf 'kernel.randomize_va_space' '2' ' '" "1.3.3 Enable ASLR"
run_command "config_set /etc/sysctl.d/60-yama.conf 'kernel.yama.ptrace_scope' '1' ' '" "1.3.4 Restrict ptrace"
run_command "sysctl --system" "1.3.5 Apply kernel settings"

start_section "1.4"
run_command "append_once /etc/security/limits.conf '* hard core 0'" "1.4.1 Disable core dumps"
run_command "config_set /etc/sysctl.d/60-coredump.conf 'fs.suid_dumpable' '0' ' '" "1.4.2 Disable suid dumping"
run_command "sysctl -p /etc/sysctl.d/60-coredump.conf" "1.4.3 Apply coredump settings"

start_section "1.5"
run_command "apt purge -y prelink 2>/dev/null || true" "1.5.1 Remove prelink"
run_command "apt purge -y apport 2>/dev/null || true" "1.5.2 Remove apport"
run_command "apt install -y unattended-upgrades" "1.5.3 Install unattended-upgrades"

start_section "1.6"
BANNER='******************************************************
*                                                    *
*          Authorized Access Only                   *
*                                                    *
******************************************************

This system is for authorized use only. Unauthorized access or use is 
prohibited and may result in disciplinary action and/or civil and 
criminal penalties.

All activities on this system are subject to monitoring and recording. 
By using this system, you expressly consent to such monitoring and 
recording.

Legal Notice:
-------------
Use of this system constitutes consent to security monitoring and 
testing. All activities are logged and monitored. Unauthorized access, 
use, or modification of this system or its data may result in 
disciplinary action, civil, and/or criminal penalties.

**Important Security Measures:**
1. **Do not share your login credentials.**
2. **Report any suspicious activity to IT security immediately.**
3. **Adhere to the security policies and guidelines.**
'

backup_file /etc/issue.net
backup_file /etc/issue
backup_file /etc/motd

echo "$BANNER" > /etc/issue.net
echo "$BANNER" > /etc/issue
echo "$BANNER" > /etc/motd
log_success "1.6.1 Set login banner"

run_command "chmod -x /etc/update-motd.d/* 2>/dev/null || true" "1.6.2 Disable standard motd scripts"
run_command "chmod 644 /etc/issue.net /etc/issue /etc/motd" "1.6.3 Set banner permissions"
run_command "chown root:root /etc/issue.net /etc/issue /etc/motd" "1.6.4 Set banner ownership"

start_section "1.7"
run_command "dpkg -l gdm3 >/dev/null 2>&1 && apt purge -y gdm3 || true" "1.7.1 Remove GDM3 if installed"

start_section "1.8"
echo "  Checking for dedicated partitions..."
MOUNT_POINTS=(/home /tmp /var /var/log /var/log/audit /var/tmp /dev/shm)
for mp in "${MOUNT_POINTS[@]}"; do
    if mount | grep -q " on $mp "; then
        log_success "$mp is on a dedicated partition"
    else
        log_warning "$mp is NOT on a dedicated partition"
    fi
done

# ============================================================================
# SECTION 2: Services
# ============================================================================

start_section "2.1"
services=(
    avahi-daemon autofs isc-dhcp-server bind9 dnsmasq vsftpd slapd
    nfs-kernel-server ypserv cups rpcbind rsync samba snmpd tftpd-hpa
    squid apache2 nginx xinetd xserver-common telnetd postfix
    nis rsh-client talk talkd telnet inetutils-telnet ldap-utils ftp tnftp lp
)
for service in "${services[@]}"; do
    if dpkg -l "$service" >/dev/null 2>&1; then
        run_command "apt purge -y $service" "2.1.x Remove $service"
    else
        log_success "2.1.x $service not installed"
    fi
done

start_section "2.4"
run_command "apt purge -y chrony 2>/dev/null || true" "2.4.1 Remove Chrony"

# Configure timesyncd (idempotent)
if ! grep -q '^\[Time\]' /etc/systemd/timesyncd.conf; then
    echo '[Time]' >> /etc/systemd/timesyncd.conf
fi
config_set /etc/systemd/timesyncd.conf 'NTP' 'time-a-wwv.nist.gov time-d-wwv.nist.gov'
config_set /etc/systemd/timesyncd.conf 'FallbackNTP' 'time-b-wwv.nist.gov time-c-wwv.nist.gov'
log_success "2.4.2-4 Configure timesyncd"

run_command "systemctl restart systemd-timesyncd" "2.4.5 Restart timesync"
run_command "systemctl enable systemd-timesyncd" "2.4.6 Enable timesync"

start_section "2.5"
run_command "chown root:root /etc/crontab /etc/cron.hourly /etc/cron.daily /etc/cron.weekly /etc/cron.monthly /etc/cron.d 2>/dev/null || true" "2.5.1 Set cron ownership"
run_command "chmod og-rwx /etc/crontab /etc/cron.hourly /etc/cron.daily /etc/cron.weekly /etc/cron.monthly /etc/cron.d 2>/dev/null || true" "2.5.2 Set cron permissions"

# ============================================================================
# SECTION 3: Network Configuration
# ============================================================================

start_section "3.1"
run_command "config_set /etc/sysctl.d/60-ipv6.conf 'net.ipv6.conf.all.disable_ipv6' '1' ' '" "3.1.1 Disable IPv6"
run_command "config_set /etc/sysctl.d/60-ipv6.conf 'net.ipv6.conf.default.disable_ipv6' '1' ' '" "3.1.2 Disable IPv6 default"
run_command "config_set /etc/sysctl.d/60-ipv6.conf 'net.ipv6.conf.lo.disable_ipv6' '1' ' '" "3.1.3 Disable IPv6 loopback"
run_command "sysctl -p /etc/sysctl.d/60-ipv6.conf" "3.1.4 Apply IPv6 settings"
run_command "apt purge -y bluez bluetooth 2>/dev/null || true" "3.1.5 Remove Bluetooth"

start_section "3.2"
modules=(dccp tipc rds sctp)
for mod in "${modules[@]}"; do
    append_once /etc/modprobe.d/disable.conf "install $mod /bin/false"
    log_success "3.2.1 Disable $mod module"
    modprobe -r "$mod" 2>/dev/null || true
done

start_section "3.3"
run_command "config_set /etc/sysctl.d/60-net.conf 'net.ipv4.ip_forward' '0' ' '" "3.3.1 Disable IP forwarding"
run_command "config_set /etc/sysctl.d/60-net.conf 'net.ipv4.conf.all.send_redirects' '0' ' '" "3.3.2 Disable redirects"
run_command "config_set /etc/sysctl.d/60-net.conf 'net.ipv4.icmp_ignore_bogus_error_responses' '1' ' '" "3.3.3 Ignore bogus errors"
run_command "config_set /etc/sysctl.d/60-net.conf 'net.ipv4.icmp_echo_ignore_broadcasts' '1' ' '" "3.3.4 Ignore ICMP broadcasts"
run_command "config_set /etc/sysctl.d/60-net.conf 'net.ipv4.conf.all.accept_redirects' '0' ' '" "3.3.5 Disable ICMP redirects"
run_command "config_set /etc/sysctl.d/60-net.conf 'net.ipv4.conf.default.accept_redirects' '0' ' '" "3.3.6 Disable default redirects"
run_command "config_set /etc/sysctl.d/60-net.conf 'net.ipv4.tcp_syncookies' '1' ' '" "3.3.7 Enable SYN cookies"
run_command "sysctl -p /etc/sysctl.d/60-net.conf" "3.3.8 Apply network settings"

# ============================================================================
# SECTION 4: Host Based Firewall
# ============================================================================

start_section "4.1"

# Install UFW if not present
run_command "apt install -y ufw" "4.1.0 Install UFW"
run_command "apt purge -y iptables-persistent 2>/dev/null || true" "4.1.1 Remove iptables-persistent"

# Configure UFW
run_command "ufw --force reset" "4.1.2 Reset UFW to defaults"
run_command "ufw allow in on lo" "4.1.3 Allow loopback inbound"
run_command "ufw allow out on lo" "4.1.4 Allow loopback outbound"
run_command "ufw deny in from 127.0.0.0/8" "4.1.5 Block external loopback"

# Detect local network and allow (be careful with this in production!)
LOCAL_NET=$(ip route | grep -oP '(?<=src )\S+' | head -1)
if [ -n "$LOCAL_NET" ]; then
    LOCAL_SUBNET=$(ip route | grep "$LOCAL_NET" | grep -oP '\d+\.\d+\.\d+\.\d+/\d+' | head -1)
    if [ -n "$LOCAL_SUBNET" ]; then
        run_command "ufw allow in from $LOCAL_SUBNET" "4.1.6 Allow local network $LOCAL_SUBNET"
    else
        log_warning "Could not detect local subnet, skipping allow rule"
    fi
fi

run_command "ufw default deny incoming" "4.1.7 Default deny incoming"
run_command "ufw default allow outgoing" "4.1.8 Default allow outgoing"
run_command "ufw deny in from ::1" "4.1.9 Block IPv6 loopback"
run_command "ufw --force enable" "4.1.10 Enable UFW"

# ============================================================================
# SECTION 5: Configure SSH Server & Access Control
# ============================================================================

start_section "5.1"

# Backup original SSH config
backup_file /etc/ssh/sshd_config

SSH_CONF='# SSH Configuration - CIS Hardened
Include /etc/ssh/sshd_config.d/*.conf

# Logging
LogLevel VERBOSE

# Authentication
PermitRootLogin no
MaxAuthTries 3
MaxSessions 2
PubkeyAuthentication yes
PasswordAuthentication yes
PermitEmptyPasswords no
KbdInteractiveAuthentication no
UsePAM yes

# Security settings
IgnoreRhosts yes
HostbasedAuthentication no
AllowAgentForwarding no
AllowTcpForwarding no
X11Forwarding no
PermitUserEnvironment no
DisableForwarding yes
GSSAPIAuthentication no

# Session management
LoginGraceTime 60
ClientAliveInterval 15
ClientAliveCountMax 2
MaxStartups 10:30:60
TCPKeepAlive no

# Display
PrintMotd no
Banner /etc/issue.net

# Cryptography
Ciphers chacha20-poly1305@openssh.com,aes256-gcm@openssh.com,aes128-gcm@openssh.com,aes256-ctr,aes192-ctr,aes128-ctr
KexAlgorithms curve25519-sha256,curve25519-sha256@libssh.org,ecdh-sha2-nistp521,ecdh-sha2-nistp384,ecdh-sha2-nistp256,diffie-hellman-group-exchange-sha256
MACs hmac-sha2-512-etm@openssh.com,hmac-sha2-256-etm@openssh.com,hmac-sha2-512,hmac-sha2-256

# Subsystems
Subsystem sftp /usr/lib/openssh/sftp-server

# Environment
AcceptEnv LANG LC_*
'

echo "$SSH_CONF" > /etc/ssh/sshd_config
log_success "5.1.1 Configure SSH server"

# Test SSH config before restarting
if sshd -t 2>/dev/null; then
    run_command "systemctl enable ssh" "5.1.2 Enable SSH service"
    run_command "systemctl restart ssh" "5.1.3 Restart SSH service"
else
    log_error "SSH configuration test failed - not restarting service"
fi

start_section "5.2"

# Configure sudo (idempotent)
mkdir -p /etc/sudoers.d
cat > /etc/sudoers.d/01_hardening << 'EOF'
# CIS Hardening - Sudo Configuration
Defaults logfile=/var/log/sudo.log
Defaults log_input,log_output
Defaults use_pty
Defaults env_reset
Defaults timestamp_timeout=15
EOF

chmod 440 /etc/sudoers.d/01_hardening
log_success "5.2.1-3 Configure sudo logging and constraints"

if visudo -c -f /etc/sudoers.d/01_hardening; then
    log_success "5.2.4 Validate sudoers syntax"
else
    log_error "Sudoers syntax validation failed"
    rm -f /etc/sudoers.d/01_hardening
fi

start_section "5.4"

backup_file /etc/login.defs

# Password aging policies
sed -i '/^PASS_MAX_DAYS/c\PASS_MAX_DAYS 180' /etc/login.defs
sed -i '/^PASS_MIN_DAYS/c\PASS_MIN_DAYS 7' /etc/login.defs
sed -i '/^PASS_WARN_AGE/c\PASS_WARN_AGE 14' /etc/login.defs
log_success "5.4.1 Set password aging policies"

run_command "useradd -D -f 30" "5.4.2 Set inactive account lock to 30 days"

# Password complexity
run_command "apt install -y libpam-pwquality" "5.4.3 Install pwquality"

backup_file /etc/pam.d/common-password

# Configure password quality (idempotent)
if grep -q "pam_pwquality.so" /etc/pam.d/common-password; then
    sed -i '/pam_pwquality.so/c\password requisite pam_pwquality.so retry=3 minlen=14 ucredit=-1 lcredit=-1 dcredit=-1 ocredit=-1' /etc/pam.d/common-password
else
    sed -i '1ipassword requisite pam_pwquality.so retry=3 minlen=14 ucredit=-1 lcredit=-1 dcredit=-1 ocredit=-1' /etc/pam.d/common-password
fi
log_success "5.4.4 Configure password complexity"

# Password reuse (idempotent)
if ! grep -q "pam_pwhistory.so" /etc/pam.d/common-password; then
    echo 'password required pam_pwhistory.so remember=5 use_authtok' >> /etc/pam.d/common-password
fi
log_success "5.4.5 Limit password reuse (5)"

# Hashing and umask
sed -i '/^ENCRYPT_METHOD/c\ENCRYPT_METHOD SHA512' /etc/login.defs
sed -i '/^UMASK/c\UMASK 027' /etc/login.defs
log_success "5.4.6 Set password hashing to SHA512 and umask to 027"

# Shell timeout
cat > /etc/profile.d/timeout.sh << 'EOF'
# Automatic logout after 30 minutes of inactivity
TMOUT=1800
readonly TMOUT
export TMOUT
EOF
chmod +x /etc/profile.d/timeout.sh
log_success "5.4.7 Set shell timeout (30 min)"

# Root account - WARNING
echo ""
echo "=================================================="
echo "WARNING: About to lock root account"
echo "Ensure you have sudo access with another user!"
echo "=================================================="
sleep 3
run_command "passwd -l root" "5.4.8 Lock root account"

# Set umask for shells (idempotent)
append_once /etc/bash.bashrc "umask 027"
append_once /root/.bash_profile "umask 027"
append_once /root/.bashrc "umask 027"
log_success "5.4.9 Set bash default umask"

start_section "5.5"

# Audit account security
run_command "awk -F: '(\$2 == \"\") { print \$1 \" does not have a password\" }' /etc/shadow | tee /var/log/empty_passwords.log" "5.5.1 Audit empty passwords"
run_command "grep '^+:' /etc/passwd | tee /var/log/legacy_passwd_entries.log || echo 'No legacy entries found'" "5.5.2 Audit legacy NIS entries"
run_command "awk -F: '(\$3 == 0) { print \$1 }' /etc/passwd | grep -v '^root\$' | tee /var/log/uid0_accounts.log || echo 'No duplicate UID 0 accounts'" "5.5.3 Audit duplicate UID 0 accounts"
run_command "awk -F: '(\$3 == 0) { print \$1\":\"\$3 }' /etc/group | tee /var/log/gid0_groups.log" "5.5.4 Audit GID 0 groups"

# Lock accounts with empty passwords
empty_password_accounts=$(awk -F: '($2 == "") { print $1 }' /etc/shadow)
if [ -n "$empty_password_accounts" ]; then
    while read -r account; do
        passwd -l "$account"
        log_success "5.5.5 Locked empty password account: $account"
    done <<< "$empty_password_accounts"
else
    log_success "5.5.5 No empty password accounts found"
fi

# ============================================================================
# SECTION 6: Logging and Auditing
# ============================================================================

start_section "6.1"

run_command "apt install -y auditd audispd-plugins" "6.1.1 Install auditd"
run_command "systemctl --now enable auditd" "6.1.2 Enable auditd service"

# Audit rules
RULES='# CIS Hardening - Audit Rules
-D
-b 8192
-f 1

# Audit log files
-w /var/log/audit/ -k auditlog
-w /etc/audit/ -p wa -k auditconfig
-w /etc/libaudit.conf -p wa -k auditconfig
-w /etc/audisp/ -p wa -k audispconfig
-w /sbin/auditctl -p x -k audittools
-w /sbin/auditd -p x -k audittools

# Special files
-a exit,always -F arch=b32 -S mknod -S mknodat -k specialfiles
-a exit,always -F arch=b64 -S mknod -S mknodat -k specialfiles

# Mount operations
-a exit,always -F arch=b32 -S mount -S umount -S umount2 -k mount
-a exit,always -F arch=b64 -S mount -S umount2 -k mount

# Time changes
-a exit,always -F arch=b32 -S adjtimex -S settimeofday -S clock_settime -k time
-a exit,always -F arch=b64 -S adjtimex -S settimeofday -S clock_settime -k time

# Cron jobs
-w /etc/cron.allow -p wa -k cron
-w /etc/cron.deny -p wa -k cron
-w /etc/cron.d/ -p wa -k cron
-w /etc/cron.daily/ -p wa -k cron
-w /etc/cron.hourly/ -p wa -k cron
-w /etc/cron.monthly/ -p wa -k cron
-w /etc/cron.weekly/ -p wa -k cron
-w /etc/crontab -p wa -k cron

# User and group changes
-w /etc/group -p wa -k etcgroup
-w /etc/passwd -p wa -k etcpasswd
-w /etc/gshadow -k etcgroup
-w /etc/shadow -k etcpasswd
-w /etc/security/opasswd -k opasswd
-w /usr/sbin/groupadd -p x -k group_modification
-w /usr/sbin/groupmod -p x -k group_modification
-w /usr/sbin/addgroup -p x -k group_modification
-w /usr/sbin/useradd -p x -k user_modification
-w /usr/sbin/usermod -p x -k user_modification
-w /usr/sbin/adduser -p x -k user_modification

# Login configuration
-w /etc/login.defs -p wa -k login
-w /etc/securetty -p wa -k login
-w /var/log/faillog -p wa -k login
-w /var/log/lastlog -p wa -k login
-w /var/log/tallylog -p wa -k login

# Network configuration
-w /etc/hosts -p wa -k hosts
-w /etc/network/ -p wa -k network

# System initialization
-w /etc/inittab -p wa -k init
-w /etc/init.d/ -p wa -k init
-w /etc/init/ -p wa -k init

# Library paths
-w /etc/ld.so.conf -p wa -k libpath

# System configuration
-w /etc/localtime -p wa -k localtime
-w /etc/sysctl.conf -p wa -k sysctl
-w /etc/modprobe.conf -p wa -k modprobe

# PAM configuration
-w /etc/pam.d/ -p wa -k pam
-w /etc/security/limits.conf -p wa -k pam
-w /etc/security/pam_env.conf -p wa -k pam
-w /etc/security/namespace.conf -p wa -k pam
-w /etc/security/namespace.init -p wa -k pam

# Mail configuration
-w /etc/aliases -p wa -k mail
-w /etc/postfix/ -p wa -k mail

# SSH configuration
-w /etc/ssh/sshd_config -k sshd

# Hostname changes
-a exit,always -F arch=b32 -S sethostname -k hostname
-a exit,always -F arch=b64 -S sethostname -k hostname

# Issue files
-w /etc/issue -p wa -k etcissue
-w /etc/issue.net -p wa -k etcissue

# Root commands
-a exit,always -F arch=b64 -F euid=0 -S execve -k rootcmd
-a exit,always -F arch=b32 -F euid=0 -S execve -k rootcmd

# Unauthorized file access attempts
-a exit,always -F arch=b64 -S open -F dir=/etc -F success=0 -k unauthedfileaccess
-a exit,always -F arch=b64 -S open -F dir=/bin -F success=0 -k unauthedfileaccess
-a exit,always -F arch=b64 -S open -F dir=/sbin -F success=0 -k unauthedfileaccess
-a exit,always -F arch=b64 -S open -F dir=/usr/bin -F success=0 -k unauthedfileaccess
-a exit,always -F arch=b64 -S open -F dir=/usr/sbin -F success=0 -k unauthedfileaccess
-a exit,always -F arch=b64 -S open -F dir=/var -F success=0 -k unauthedfileaccess
-a exit,always -F arch=b64 -S open -F dir=/home -F success=0 -k unauthedfileaccess
-a exit,always -F arch=b64 -S open -F dir=/srv -F success=0 -k unauthedfileaccess

# Privilege escalation
-w /bin/su -p x -k priv_esc
-w /usr/bin/sudo -p x -k priv_esc
-w /etc/sudoers -p rw -k priv_esc

# Power operations
-w /sbin/shutdown -p x -k power
-w /sbin/poweroff -p x -k power
-w /sbin/reboot -p x -k power
-w /sbin/halt -p x -k power

# Sudoers scope
-w /etc/sudoers -p wa -k scope
-w /etc/sudoers.d -p wa -k scope

# User emulation
-a always,exit -F arch=b64 -C euid!=uid -F auid!=unset -S execve -k user_emulation
-a always,exit -F arch=b32 -C euid!=uid -F auid!=unset -S execve -k user_emulation

# System locale
-a always,exit -F arch=b64 -S sethostname,setdomainname -k system-locale
-a always,exit -F arch=b32 -S sethostname,setdomainname -k system-locale
-w /etc/issue -p wa -k system-locale
-w /etc/issue.net -p wa -k system-locale
-w /etc/hosts -p wa -k system-locale
-w /etc/networks -p wa -k system-locale
-w /etc/network/ -p wa -k system-locale

# Session tracking
-w /var/run/utmp -p wa -k session
-w /var/log/wtmp -p wa -k session
-w /var/log/btmp -p wa -k session
-w /var/log/lastlog -p wa -k logins
-w /var/run/faillock -p wa -k logins

# MAC policy
-w /etc/apparmor/ -p wa -k MAC-policy
-w /etc/apparmor.d/ -p wa -k MAC-policy
'

backup_file /etc/audit/rules.d/50-scope.rules
echo "$RULES" > /etc/audit/rules.d/50-scope.rules
log_success "6.1.3 Configure audit rules"

# Configure auditd storage (idempotent)
backup_file /etc/audit/auditd.conf
config_set /etc/audit/auditd.conf 'max_log_file' '50' ' '
config_set /etc/audit/auditd.conf 'max_log_file_action' 'rotate' ' '
config_set /etc/audit/auditd.conf 'num_logs' '10' ' '
config_set /etc/audit/auditd.conf 'disk_full_action' 'rotate' ' '
config_set /etc/audit/auditd.conf 'space_left_action' 'email' ' '
log_success "6.1.4 Configure auditd storage"

run_command "service auditd restart" "6.1.5 Restart auditd"

start_section "6.2"

# Configure rsyslog
run_command "apt install -y rsyslog" "6.2.1 Install rsyslog"
run_command "systemctl --now enable rsyslog" "6.2.2 Enable rsyslog"

# Configure logging (idempotent)
append_once /etc/rsyslog.d/50-default.conf "*.emerg :omusrmsg:*"
append_once /etc/rsyslog.d/50-default.conf "mail.* -/var/log/mail.log"
append_once /etc/rsyslog.d/50-default.conf "auth,authpriv.* /var/log/auth.log"
log_success "6.2.3 Configure rsyslog rules"

run_command "systemctl restart rsyslog" "6.2.4 Restart rsyslog"

# Secure log permissions
run_command "find /var/log -type f -exec chmod 640 {} \; 2>/dev/null || true" "6.2.5 Secure log file permissions"
run_command "find /var/log -type d -exec chmod 750 {} \; 2>/dev/null || true" "6.2.6 Secure log directory permissions"
run_command "chmod 640 /var/log/sudo.log 2>/dev/null || touch /var/log/sudo.log && chmod 640 /var/log/sudo.log" "6.2.7 Secure sudo log"

start_section "6.3"

# Configure logrotate
cat > /etc/logrotate.d/sudo << 'EOF'
/var/log/sudo.log {
    rotate 12
    monthly
    compress
    missingok
    notifempty
}
EOF
log_success "6.3.1 Configure sudo log rotation"

# Configure systemd-journal (idempotent)
backup_file /etc/systemd/journald.conf
config_set /etc/systemd/journald.conf 'Storage' 'persistent'
config_set /etc/systemd/journald.conf 'SystemMaxUse' '250M'
log_success "6.3.2 Configure systemd journal"

run_command "systemctl restart systemd-journald" "6.3.3 Restart journald"

start_section "6.4"

# Enable process accounting
run_command "apt install -y acct" "6.4.1 Install process accounting"
run_command "systemctl --now enable psacct" "6.4.2 Enable process accounting"

# Configure process tracking in auditd
cat > /etc/audit/rules.d/50-processes.rules << 'EOF'
# Process execution monitoring
-w /usr/bin/ -p x -k processes
-a always,exit -F arch=b64 -S execve -k processes
EOF
log_success "6.4.3 Configure process auditing"

run_command "service auditd restart" "6.4.4 Reload audit rules"

# ============================================================================
# SECTION 7: File Permissions
# ============================================================================

start_section "7.1"

run_command "chmod 644 /etc/passwd" "7.1.1 Set /etc/passwd permissions (644)"
run_command "chown root:root /etc/passwd" "7.1.2 Verify /etc/passwd ownership"
run_command "chmod 640 /etc/shadow" "7.1.3 Set /etc/shadow permissions (640)"
run_command "chown root:shadow /etc/shadow" "7.1.4 Set /etc/shadow ownership"
run_command "chmod 644 /etc/group" "7.1.5 Set /etc/group permissions (644)"
run_command "chown root:root /etc/group" "7.1.6 Verify /etc/group ownership"
run_command "chmod 640 /etc/gshadow" "7.1.7 Set /etc/gshadow permissions (640)"
run_command "chown root:shadow /etc/gshadow" "7.1.8 Set /etc/gshadow ownership"

# Backup files
if [ -f /etc/passwd- ]; then
    run_command "chmod 600 /etc/passwd-" "7.1.9 Secure /etc/passwd- backup"
    run_command "chown root:root /etc/passwd-" "7.1.10 Verify /etc/passwd- ownership"
fi

if [ -f /etc/shadow- ]; then
    run_command "chmod 600 /etc/shadow-" "7.1.11 Secure /etc/shadow- backup"
    run_command "chown root:shadow /etc/shadow-" "7.1.12 Set /etc/shadow- ownership"
fi

if [ -f /etc/group- ]; then
    run_command "chmod 600 /etc/group-" "7.1.13 Secure /etc/group- backup"
    run_command "chown root:root /etc/group-" "7.1.14 Verify /etc/group- ownership"
fi

if [ -f /etc/gshadow- ]; then
    run_command "chmod 600 /etc/gshadow-" "7.1.15 Secure /etc/gshadow- backup"
    run_command "chown root:shadow /etc/gshadow-" "7.1.16 Set /etc/gshadow- ownership"
fi

# ============================================================================
# Final Summary
# ============================================================================

echo ""
echo "============================================================"
echo "  CIS HARDENING COMPLETE"
echo "============================================================"
echo ""
echo "Summary:"
echo "--------"

# Count successes and errors
total_success=$(grep -r "\[✓\]" "$LOG_DIR/section_logs/" 2>/dev/null | wc -l)
total_errors=$(grep -r "\[✗\]" "$LOG_DIR/section_logs/" 2>/dev/null | wc -l)
total_warnings=$(grep -r "\[!\]" "$LOG_DIR/section_logs/" 2>/dev/null | wc -l)

echo "✓ Successful operations: $total_success"
echo "✗ Failed operations: $total_errors"
echo "! Warnings: $total_warnings"
echo ""

if [ "$total_errors" -gt 0 ]; then
    echo "Errors found:"
    grep -r "\[✗\]" "$LOG_DIR/section_logs/" | tee "$LOG_DIR/error_summary.log"
    echo ""
fi

if [ "$total_warnings" -gt 0 ]; then
    echo "Warnings found:"
    grep -r "\[!\]" "$LOG_DIR/section_logs/" | tee "$LOG_DIR/warning_summary.log"
    echo ""
fi

echo "Full logs available in: $LOG_DIR"
echo "Backups available in: $BACKUP_DIR"
echo ""
echo "IMPORTANT POST-INSTALLATION STEPS:"
echo "1. Review the error and warning logs"
echo "2. Test SSH access before logging out!"
echo "3. Verify sudo access works for your user"
echo "4. Review firewall rules: ufw status verbose"
echo "5. Consider rebooting the system to apply all changes"
echo ""
echo "============================================================"
