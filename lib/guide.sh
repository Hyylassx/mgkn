# shellcheck shell=bash
# Beginner help: explanations, confirmations, guided setup

explain() {
    printf '\n%s' "$C_B"
    case "$1" in
    migrate) printf 'MOVE TO A NEW BOOTLOADER%s\n' "$C_0"; cat << 'T'
A bootloader is the small program that starts Linux when you power on.
Fedora uses GRUB. This step adds Limine or rEFInd. GRUB is NOT removed.
  1. Installs efibootmgr and the bootloader (Limine also adds the Terra repo)
  2. Saves the location of your EFI partition (ESP) in /etc/myfedorasetup
  3. Copies the bootloader to the ESP (Limine also replaces the fallback
     file EFI/BOOT/BOOTX64.EFI)
  4. Adds hooks so future kernel updates are handled automatically
  5. Adds a firmware boot entry, if it is missing
  6. Optionally sets up Secure Boot signing (you are asked first)
If it does not boot: open your firmware boot menu and choose "Fedora".
T
    ;;
    extras) printf 'EXTRAS%s\n' "$C_0"; cat << 'T'
Optional add-ons. Pick only what you want. Type ?7 (for example) in the
list to read about an item before choosing it.
T
    ;;
    sign) printf 'SIGN BOOT FILES%s\n' "$C_0"; cat << 'T'
Secure Boot only starts files signed with a key your firmware trusts.
This installs sbctl if needed, creates your keys if none exist, and signs
your kernels and bootloaders. Enrolling keys is always asked separately.
T
    ;;
    1) printf 'Wayland desktop%s\n' "$C_0"; echo "Installs MangoWM or Hyprland with the greetd login screen, and disables GDM." ;;
    2) printf 'CachyOS kernel%s\n' "$C_0"; echo "A performance-tuned kernel from a third-party COPR repo. Needs a fairly recent CPU (x86-64-v3)." ;;
    3) printf 'sbctl%s\n' "$C_0"; echo "Installs the Secure Boot key tool and creates keys. Signs nothing yet." ;;
    4) printf 'Fish%s\n' "$C_0"; echo "Installs the fish shell and REPLACES ~/.config/fish/config.fish. Your login shell stays the same." ;;
    5) printf 'Starship%s\n' "$C_0"; echo "Installs the prompt and JetBrains Mono font, and REPLACES ~/.config/starship.toml." ;;
    6) printf 'nano%s\n' "$C_0"; echo "Installs nano and REPLACES /etc/nanorc." ;;
    7) printf 'NVIDIA driver%s\n' "$C_0"; echo "Adds RPM Fusion, installs the proprietary driver and disables nouveau. Skipped without an NVIDIA GPU." ;;
    8) printf 'CachyOS hooks%s\n' "$C_0"; echo "Rebuilds and signs extra kernel modules (such as NVIDIA) when a CachyOS kernel is installed." ;;
    9) printf 'Remove GNOME%s\n' "$C_0"; echo "DANGER: removes the GNOME desktop and GDM. Have another desktop working first." ;;
    10) printf 'Remove GRUB%s\n' "$C_0"; echo "DANGER: removes your fallback bootloader. Only after Limine/rEFInd has booted successfully." ;;
    *) printf '%s\n' "$C_0"; echo "No help for '$1'." ;;
    esac
}

# show the explanation, then ask before doing anything
intro() {
    explain "$1"
    echo
    confirm "Continue?" y
}

guided_setup() {
    printf '\n%sGUIDED SETUP%s: 3 steps. Nothing changes until you agree.\n' "$C_B" "$C_0"
    echo "Tip: in a virtual machine, take a snapshot first."
    printf '\n%sStep 1/3: check your system%s\n' "$C_B" "$C_0"
    show_status
    printf '\n%sStep 2/3: bootloader%s\n' "$C_B" "$C_0"
    if intro migrate; then
        if confirm "Preview the commands first (changes nothing)?" y; then
            ( DRY_RUN=1; migrate_bootloader )
            confirm "Run it for real now?" n && migrate_bootloader
        else
            migrate_bootloader
        fi
    fi
    printf '\n%sStep 3/3: extras%s\n' "$C_B" "$C_0"
    if confirm "Look at the optional extras?" n; then run_extras; fi
    summary
    cat << 'T'

What next?
  1. Reboot. You should see the new bootloader menu.
  2. Run ./install.sh --status to check the result.
  3. Keep GRUB until you have booted the new loader a few times.
T
}
