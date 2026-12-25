# shellcheck shell=bash
# Bootloader migration, NVRAM, GRUB removal

enable_terra() {
    rpm -q terra-release >/dev/null 2>&1 && return 0
    log "Enabling the Terra repository..."
    # shellcheck disable=SC2016
    root dnf install -y --nogpgcheck \
        --repofrompath 'terra,https://repos.fyralabs.com/terra$releasever' \
        terra-release terra-gpg-keys
}

need_pkg() {
    rpm -q "$1" >/dev/null 2>&1 && return 0
    (( DRY_RUN )) || confirm "Package '$1' is not installed. Install it?" y || die "Cancelled."
    if [[ "$1" == limine ]]; then enable_terra; fi
    root dnf install -y "$1"
}

add_nvram_entry() {
    local esp="$1" label="$2" loader="$3" dev disk part
    if efibootmgr -v 2>/dev/null | grep -iF "$loader" >/dev/null; then
        log "Firmware boot entry $label already exists."
        return 0
    fi
    dev="$(findmnt -rno SOURCE -M "$esp" 2>/dev/null | head -n 1 || true)"
    disk="$(lsblk -no PKNAME "$dev" 2>/dev/null | head -n 1 || true)"
    part="$(lsblk -no PARTN "$dev" 2>/dev/null | tr -d '[:space:]' || true)"
    if [[ -z "$disk" || -z "$part" ]]; then
        warn "ESP disk not detected; boot entry $label was not created."
        return 0
    fi
    root efibootmgr --create --disk "/dev/$disk" --part "$part" --label "$label" --loader "$loader"
}

install_limine() {
    local esp="$1" src
    need_pkg limine
    src="$(rpm -ql limine 2>/dev/null | grep -i "/${BOOT_EFI}$" | head -n 1 || true)"
    if (( DRY_RUN )); then src="${src:-/usr/share/limine/$BOOT_EFI}"
    elif [[ ! -f "$src" ]]; then die "Limine EFI file not found."
    fi
    root install -D -m 0644 "$src" "$esp/EFI/limine/limine_$SUF.efi"
    root install -D -m 0644 "$src" "$esp/EFI/BOOT/$BOOT_EFI"
    install_hook 99-limine.install
    install_hook 99-sbctl-sign.install
    root rm -f /etc/kernel/install.d/99-refind-sbctl.install
    root dracut --regenerate-all --force
    root /etc/kernel/install.d/99-limine.install add "$(uname -r)"
    add_nvram_entry "$esp" Limine "\\EFI\\limine\\limine_$SUF.efi"
}

install_refind() {
    local esp="$1"
    case "$esp" in /boot|/boot/efi|/efi) ;; *) die "rEFInd needs the ESP at /boot, /boot/efi, or /efi." ;; esac
    need_pkg refind
    root refind-install --yes
    install_hook 99-sbctl-sign.install
    root rm -f /etc/kernel/install.d/99-limine.install /etc/kernel/install.d/99-refind-sbctl.install
    add_nvram_entry "$esp" rEFInd "\\EFI\\refind\\refind_$SUF.efi"
}

migrate_bootloader() {
    local esp choice="$BOOT"
    [[ -d /sys/firmware/efi ]] || die "A UEFI system is required."
    esp="$(find_esp)" || die "ESP not found."
    if [[ -z "$choice" ]]; then
        if (( YES )); then choice=limine
        else choice="$(prompt "Which one? 1) Limine (simple)  2) rEFInd (graphical) [1]: " 1)"
        fi
    fi
    case "$choice" in
        1|limine) choice=limine ;;
        2|refind) choice=refind ;;
        *) die "Invalid bootloader choice: $choice" ;;
    esac
    arch_names
    need_pkg efibootmgr
    root install -d -m 0755 /etc/myfedorasetup
    write_root /etc/myfedorasetup/esp-path <<< "$esp"
    "install_$choice" "$esp"
    LOADER="$choice"
    setup_secureboot "$esp"
}

remove_grub() {
    local esp num
    esp="$(find_esp || true)"
    if ! current_boot_entry | grep -iE 'limine|refind' >/dev/null; then
        warn "Boot through Limine/rEFInd first, then remove GRUB."
        NOTES+=("GRUB removal postponed")
        return 0
    fi
    echo "WILL BE REMOVED: grub2-*, shim-*, mokutil, grubby, os-prober, /boot/grub2,"
    echo "              ${esp:-<ESP>}/EFI/fedora, fbx64.efi, the 'Fedora' boot entry"
    # --remove-grub counts as confirmation
    if (( ! REMOVE_GRUB )); then
        [[ "$(prompt "Continue? [y/N]: " n)" == [Yy]* ]] || { log "Skipped."; return 0; }
    fi
    root dnf remove -y --noautoremove --setopt=protected_packages= 'grub2-*' 'shim-*' mokutil grubby os-prober
    root rm -rf /boot/grub2
    if [[ -n "$esp" ]]; then
        root rm -rf "$esp/EFI/fedora"
        root rm -f "$esp/EFI/BOOT/fbx64.efi"
    fi
    for num in $(efibootmgr 2>/dev/null | sed -n 's/^Boot\([0-9A-Fa-f]\{4\}\)\*\? Fedora\([[:space:]].*\)\?$/\1/p'); do
        root efibootmgr -b "$num" -B || warn "Failed to delete Boot$num"
    done
    NOTES+=("GRUB2/shim removed")
}
