# shellcheck shell=bash
# Basics: output, input, command execution, ESP

if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
    C_B=$'\e[1m' C_G=$'\e[32m' C_R=$'\e[31m' C_Y=$'\e[33m' C_0=$'\e[0m'
else
    C_B="" C_G="" C_R="" C_Y="" C_0=""
fi
LOADER="unchanged" SB_STATE="unchanged"
HOOKS_DONE=() NOTES=()

log()  { printf '==> %s\n' "$*"; }
warn() { printf '    %s[!] %s%s\n' "$C_Y" "$*" "$C_0" >&2; }
die()  { printf '%sError: %s%s\n' "$C_R" "$*" "$C_0" >&2; exit 1; }
ok()   { printf '  %s✓%s %s\n' "$C_G" "$C_0" "$*"; }
bad()  { printf '  %s✗%s %s\n' "$C_R" "$C_0" "$*"; }

# prompt "text" default -> answer on stdout
prompt() {
    local reply=""
    if { : < /dev/tty; } 2>/dev/null; then
        read -r -p "$1" reply < /dev/tty || true
    else
        read -r -p "$1" reply || true
    fi
    printf '%s' "${reply:-$2}"
}

# confirm "question" y|n ; --yes uses the default
confirm() {
    local reply="$2" hint="[y/N]"
    if [[ "$2" == y ]]; then hint="[Y/n]"; fi
    if (( ! YES )); then reply="$(prompt "$1 $hint: " "$2")"; fi
    [[ "$reply" == [Yy]* ]]
}

run() {
    if (( DRY_RUN )); then printf '  [DRY-RUN] %s\n' "$*"; return 0; fi
    "$@"
}
root() { run sudo "$@"; }

# write_root /path  (content from stdin)
write_root() {
    if (( DRY_RUN )); then
        cat > /dev/null
        printf '  [DRY-RUN] write %s\n' "$1"
    else
        sudo tee "$1" > /dev/null
    fi
}

# the Fedora ESP is readable by root only
is_file() { sudo test -f "$1"; }
is_dir()  { sudo test -d "$1"; }
has()     { command -v "$1" >/dev/null 2>&1; }

arch_names() {
    case "$(uname -m)" in
        aarch64) SUF=aa64;    BOOT_EFI=BOOTAA64.EFI ;;
        riscv64) SUF=riscv64; BOOT_EFI=BOOTRISCV64.EFI ;;
        *)       SUF=x64;     BOOT_EFI=BOOTX64.EFI ;;
    esac
}

find_esp() {
    local m i pick
    local -a list=()
    for m in /boot/efi /boot /efi; do
        if findmnt -rn -M "$m" -t vfat,msdos >/dev/null 2>&1; then echo "$m"; return 0; fi
    done
    mapfile -t list < <(findmnt -rno TARGET -t vfat,msdos 2>/dev/null)
    if (( ${#list[@]} == 0 )); then return 1; fi
    if (( ${#list[@]} == 1 || YES || DRY_RUN )); then echo "${list[0]}"; return 0; fi
    for i in "${!list[@]}"; do echo "  $((i + 1))) ${list[i]}" >&2; done
    pick="$(prompt "Choose the ESP [1-${#list[@]}, 0 to cancel]: " 0)"
    [[ "$pick" =~ ^[1-9][0-9]*$ ]] && (( pick <= ${#list[@]} )) || return 1
    echo "${list[pick - 1]}"
}

preflight() {
    [[ $EUID -ne 0 ]] || die "Do not run as root. Use your normal user."
    has sudo || die "sudo is required."
    sudo -v || die "sudo authentication failed."
    if ! grep -q '^ID=fedora$' /etc/os-release 2>/dev/null; then
        warn "This script is made for Fedora."
    fi
    mkdir -p "$(dirname "$LOG_FILE")"
    exec > >(tee >(sed -u 's/\x1b\[[0-9;]*m//g' >> "$LOG_FILE")) 2>&1
}

has_nvidia() {
    local d
    for d in /sys/bus/pci/devices/*; do
        [[ "$(cat "$d/vendor" 2>/dev/null)" == 0x10de ]] || continue
        [[ "$(cat "$d/class" 2>/dev/null)" == 0x030[02]* ]] && return 0
    done
    return 1
}

current_boot_entry() {
    local all cur
    all="$(efibootmgr 2>/dev/null || true)"
    cur="$(awk '/^BootCurrent:/ {print $2}' <<< "$all")"
    if [[ -n "$cur" ]]; then grep "^Boot$cur" <<< "$all" | cut -f1 || true; fi
}

snapshot() {
    local esp fw="Legacy/BIOS" free="n/a" dual="no" gpu="non-NVIDIA" sb="not installed"
    if [[ -d /sys/firmware/efi ]]; then fw=UEFI; fi
    esp="$(find_esp || true)"
    if [[ -n "$esp" ]]; then
        free="$(df -hP "$esp" 2>/dev/null | awk 'NR==2 {print $4}' || true)"
        if is_dir "$esp/EFI/Microsoft/Boot"; then dual="Windows detected"; fi
    fi
    if has_nvidia; then gpu="NVIDIA"; fi
    if has sbctl; then sb="installed"; fi
    printf '%s\n' "------------------------------------------------" \
        "  Firmware : $fw" "  ESP      : ${esp:-not found} (free ${free:-n/a})" \
        "  Boot     : $(current_boot_entry)" "  Dualboot : $dual" \
        "  GPU      : $gpu" "  sbctl    : $sb"
    if (( DRY_RUN )); then echo "  Mode     : DRY-RUN"; fi
    echo "------------------------------------------------"
}

summary() {
    printf '\n%s== Summary ==%s\n' "$C_B" "$C_0"
    echo "  Bootloader  : $LOADER"
    echo "  Secure Boot : $SB_STATE"
    echo "  Hooks       : ${HOOKS_DONE[*]:-none}"
    echo "  Log         : $LOG_FILE"
    if (( ${#NOTES[@]} )); then printf '  - %s\n' "${NOTES[@]}"; fi
}

install_hook() {
    [[ -f "$ROOT/hooks/$1" ]] || die "Hook $1 is missing."
    root install -D -m 0755 "$ROOT/hooks/$1" "/etc/kernel/install.d/$1"
    HOOKS_DONE+=("$1")
}
