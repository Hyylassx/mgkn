#!/usr/bin/bash
# myfedorasetup - setup pasca-install Fedora
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE="$HOME/.cache/myfedorasetup.log"
YES=0 DRY_RUN=0 MODE=menu
BOOT="" EXTRAS="" WM="" REMOVE_GRUB=0 REMOVE_GNOME=0

for mod in core boot secureboot extras guide; do
    # shellcheck source=/dev/null
    source "$ROOT/lib/$mod.sh"
done

usage() {
    cat << 'USAGE'
Usage: ./install.sh [options]     (no options = interactive menu)
  --status                check boot status (read-only)
  --sign                  create sbctl keys & sign all boot files
  --dry-run               show commands without running them
  -y, --yes               no questions (default: move to Limine)
  --boot=limine|refind    move to this bootloader
  --extras=1,4,5|all      extras selection
  --wm=mango|hyprland     install a Wayland session
  --kernel=cachyos|skip   install the CachyOS kernel
  --nvidia                install the NVIDIA driver
  --remove-gnome          remove GNOME/GDM
  --remove-grub           remove GRUB2 (boot from Limine/rEFInd first)
USAGE
}

add_extra() { EXTRAS="${EXTRAS:+$EXTRAS,}$1"; }

for arg in "$@"; do
    case "$arg" in
        --status)         MODE=status ;;
        --sign)           MODE=sign ;;
        --dry-run)        DRY_RUN=1 ;;
        -y|--yes)         YES=1 ;;
        --boot=*)         BOOT="${arg#*=}" ;;
        --extras=*)       add_extra "${arg#*=}" ;;
        --wm=*)           WM="${arg#*=}"; add_extra 1 ;;
        --kernel=cachyos) add_extra 2 ;;
        --kernel=skip)    ;;
        --nvidia)         add_extra 7 ;;
        --remove-gnome)   REMOVE_GNOME=1; add_extra 9 ;;
        --remove-grub)    REMOVE_GRUB=1 ;;
        -h|--help)        usage; exit 0 ;;
        *)                die "Unknown option: $arg (see --help)" ;;
    esac
done

main_menu() {
    local pick rc
    while true; do
        printf '\n%s=== myfedorasetup: what do you want to do? ===%s\n' "$C_B" "$C_0"
        cat << 'MENU'
  1) Guided setup        step by step (start here if you are new)
  2) Check my system     read-only, always safe
  3) Move bootloader     GRUB stays as a fallback
  4) Preview bootloader  shows commands, changes nothing
  5) Extras              desktop, kernel, drivers, shell
  6) Sign boot files     for Secure Boot
  0) Exit
MENU
        pick="$(prompt "Choose [0-6] (Enter = 1): " 1)"
        case "$pick" in
            0) return 0 ;;
            [1-6]) ;;
            *) warn "Please type a number from 0 to 6."; continue ;;
        esac
        # subshell: an error in one action does not close the menu
        set +e
        (
            set -e
            case "$pick" in
                1) guided_setup ;;
                2) show_status ;;
                3) if intro migrate; then migrate_bootloader; summary; fi ;;
                4) explain migrate; DRY_RUN=1; migrate_bootloader; summary ;;
                5) explain extras; run_extras; summary ;;
                6) if intro sign; then sign_everything; summary; fi ;;
            esac
        )
        rc=$?
        set -e
        if (( rc )); then warn "That step failed (code $rc). Details are in $LOG_FILE"; fi
        prompt "Press Enter to return to the menu..." "" > /dev/null
    done
}

preflight
case "$MODE" in
    status) show_status ;;
    sign)   sign_everything ;;
    menu)
        if (( ! YES && ! REMOVE_GRUB )) && [[ -z "$BOOT$EXTRAS" ]]; then
            [[ -t 0 ]] || die "The menu needs a terminal. See --help."
            snapshot
            main_menu
        else
            snapshot
            if [[ -n "$BOOT" || ( -z "$EXTRAS" && $REMOVE_GRUB -eq 0 ) ]]; then
                migrate_bootloader
            fi
            if [[ -n "$EXTRAS" ]]; then run_extras; fi
            if (( REMOVE_GRUB )); then remove_grub; fi
            summary
        fi ;;
esac
log "Done."
