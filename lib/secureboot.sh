# shellcheck shell=bash
# sbctl: keys, signing, status

KEY=/var/lib/sbctl/keys/db/db.pem

ensure_sbctl() {
    if ! rpm -q sbctl >/dev/null 2>&1; then
        enable_terra
        if ! root dnf install -y sbctl; then
            root dnf copr enable -y chenxiaolong/sbctl
            root dnf install -y sbctl
        fi
    fi
    if ! is_file "$KEY"; then root sbctl create-keys; fi
}

# files we sign (EFI/fedora and Microsoft are skipped on purpose)
sign_targets() {
    local f
    for f in /boot/vmlinuz-*; do
        if [[ -f "$f" ]]; then echo "$f"; fi
    done
    sudo find "$1/EFI" -type f \( -iname '*.efi' -o -name 'vmlinuz-*' \) \
        ! -iname 'fbx64.efi' ! -path '*/EFI/fedora/*' ! -path '*/EFI/Microsoft/*' 2>/dev/null || true
}

sign_all_targets() {
    local f failed=0
    local -a list
    mapfile -t list < <(sign_targets "$1")
    for f in "${list[@]}"; do
        root sbctl sign -s "$f" || { warn "Signing failed: $f"; failed=1; }
    done
    if (( DRY_RUN )); then SB_STATE="unchanged (dry-run)"
    elif (( failed )); then SB_STATE="some files FAILED to sign"
    else SB_STATE="keys ready, files signed"
    fi
}

enroll_if_setup_mode() {
    sudo sbctl status 2>/dev/null | grep -E 'Setup Mode:.*Enabled' >/dev/null || return 0
    # never automatic, even with --yes
    if (( ! YES )) && confirm "Setup Mode is on. Enroll your keys + Microsoft keys now?" n; then
        root sbctl enroll-keys -m
    else
        NOTES+=("Enroll keys later: sudo sbctl enroll-keys -m")
    fi
}

setup_secureboot() {
    if ! confirm "Set up Secure Boot (create keys and sign bootloader & kernels)?" y; then
        SB_STATE="skipped"
        return 0
    fi
    ensure_sbctl
    sign_all_targets "$1"
    enroll_if_setup_mode
    root sbctl verify || warn "Check the verify output above."
}

sign_everything() {
    local esp
    esp="$(find_esp)" || die "ESP not found."
    ensure_sbctl
    sign_all_targets "$esp"
    enroll_if_setup_mode
    root sbctl verify || true
}

show_status() {
    local esp f
    printf '\n%s== Boot status ==%s\n' "$C_B" "$C_0"
    esp="$(find_esp)" || { bad "ESP not found"; return 0; }
    ok "ESP: $esp"
    ok "Current boot: $(current_boot_entry)"
    has sbctl || { bad "sbctl is not installed (normal before setup)"; return 0; }
    sudo sbctl status 2>/dev/null | sed 's/^/  /' || true
    while IFS= read -r f; do
        if sudo sbctl verify "$f" 2>&1 | grep '✓' >/dev/null; then ok "$f"
        else bad "$f (not signed)"
        fi
    done < <(sign_targets "$esp")
}
