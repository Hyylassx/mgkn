# shellcheck shell=bash
# Extras menu; each choice is one extra_N function

extra_1() { # Wayland session
    local wm="$WM" session
    local -a pkgs
    if [[ -z "$wm" ]] && (( ! YES )); then
        wm="$(prompt "Wayland: 1) MangoWM  2) Hyprland  3) Skip [1]: " 1)"
    fi
    case "${wm:-mango}" in
        1|mango)    pkgs=(mango); session=mango ;;
        2|hyprland) pkgs=(hyprland hyprlock hyprsunset); session=Hyprland ;;
        3|skip)     return 0 ;;
        *)          die "Invalid Wayland choice: $wm" ;;
    esac
    root dnf install -y "${pkgs[@]}" greetd foot xwayland-satellite
    root systemctl disable gdm.service || true
    root mkdir -p /etc/greetd
    printf '[terminal]\nvt = 1\n\n[default_session]\ncommand = "%s"\nuser = "%s"\n' "$session" "$USER" \
        | write_root /etc/greetd/config.toml
    root systemctl enable greetd.service
    NOTES+=("greetd session: $session")
}

extra_2() { # CachyOS kernel
    root dnf copr enable -y bieszczaders/kernel-cachyos
    root dnf install -y --setopt=allow_vendor_change=False kernel-cachyos kernel-cachyos-devel-matched
}

extra_3() { ensure_sbctl; }

extra_4() {
    root dnf install -y fish
    run install -D -m 0644 "$ROOT/config/fish.conf" "$HOME/.config/fish/config.fish"
}

extra_5() {
    root dnf install -y starship jetbrains-mono-fonts
    run install -D -m 0644 "$ROOT/config/starship.toml" "$HOME/.config/starship.toml"
}

extra_6() {
    root dnf install -y nano
    printf '%s\n' 'include /usr/share/nano/*.nanorc' 'set nohelp' 'set minibar' 'set softwrap' \
        'set tabsize 4' 'set tabstospaces' 'set autoindent' | write_root /etc/nanorc
}

extra_7() { # NVIDIA
    local v
    if ! has_nvidia; then
        warn "No NVIDIA GPU detected, skipped."
        return 0
    fi
    if ! dnf repolist --enabled 2>/dev/null | grep rpmfusion-nonfree >/dev/null; then
        v="$(rpm -E %fedora)"
        root dnf install -y \
            "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$v.noarch.rpm" \
            "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$v.noarch.rpm"
    fi
    root dnf install -y akmod-nvidia xorg-x11-drv-nvidia-cuda xorg-x11-drv-nvidia-libs.i686 \
        vulkan-tools mesa-vulkan-drivers.i686
    printf 'blacklist nouveau\noptions nouveau modeset=0\n' | write_root /etc/modprobe.d/blacklist-nouveau.conf
    root dracut --regenerate-all --force
}

extra_8() { install_hook 40-cachyos-akmods.install; install_hook 89-copy-vmlinuz.install; }

extra_9() { # remove GNOME
    # with --yes this needs --remove-gnome
    if (( ! REMOVE_GNOME )); then
        confirm "Remove GNOME/GDM?" n || return 0
    fi
    root systemctl disable gdm.service || true
    root dnf remove -y --noautoremove --setopt=protected_packages= gnome-shell 'gnome-session*' gdm
    NOTES+=("GNOME/GDM removed")
}

extra_10() { remove_grub; }

run_extras() {
    local sel="$EXTRAS" n bad_input
    local -a chosen
    while true; do
        if [[ -z "$EXTRAS" ]]; then
            printf '  %s\n' "1) Wayland desktop (MangoWM/Hyprland)" "2) CachyOS kernel" \
                "3) sbctl + keys" "4) Fish shell" "5) Starship prompt + font" "6) nano editor" \
                "7) NVIDIA driver" "8) CachyOS kernel hooks" "9) [DANGER] Remove GNOME" "10) [DANGER] Remove GRUB"
            sel="$(prompt "Numbers like 4,5 | all = 1-8 | ?7 = explain | 0 = back: " 0)"
        fi
        sel="${sel// /}"
        if [[ "$sel" == \?* ]]; then explain "${sel#\?}"; continue; fi
        sel="${sel//all/1,2,3,4,5,6,7,8}"
        if [[ "$sel" == 0 ]]; then return 0; fi
        IFS=, read -r -a chosen <<< "$sel"
        bad_input=""
        for n in "${chosen[@]}"; do
            [[ "$n" =~ ^([1-9]|10)$ ]] || bad_input="$n"
        done
        if [[ -n "$bad_input" ]]; then
            [[ -z "$EXTRAS" ]] || die "Invalid extras choice: $bad_input"
            warn "Invalid choice: $bad_input"; continue
        fi
        mapfile -t chosen < <(printf '%s\n' "${chosen[@]}" | sort -nu)
        if [[ -z "$EXTRAS" ]]; then
            for n in "${chosen[@]}"; do explain "$n"; done
            confirm "Install / apply these?" y || continue
        fi
        break
    done
    for n in "${chosen[@]}"; do
        log "Extra $n"
        "extra_$n"
    done
}
