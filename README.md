# myfedorasetup

A beginner-friendly Fedora post-install script. Run it as your normal user:

    chmod +x install.sh hooks/*
    ./install.sh

Choose **1) Guided setup** if you are new. It explains each step and asks first.
In a virtual machine, take a snapshot before you start.

## What the script does

At start it asks for your sudo password, shows a short system summary
(firmware, EFI partition, current boot entry, Windows, GPU, sbctl) and writes a
log to `~/.cache/myfedorasetup.log`.

### Move bootloader (GRUB stays installed)

| Change | Limine | rEFInd |
|---|---|---|
| Packages | efibootmgr, limine (Terra repo) | efibootmgr, refind |
| EFI partition | `EFI/limine/`, replaces `EFI/BOOT/BOOTX64.EFI`, kernels in `EFI/fedora-limine/` | files added by `refind-install` |
| Kernel hooks | `99-limine.install`, `99-sbctl-sign.install` | `99-sbctl-sign.install` |
| Other | rebuilds all initramfs, writes `limine.conf` | |

Both save the EFI partition path in `/etc/myfedorasetup/esp-path` and add a
firmware boot entry if it is missing. (File names are for x86_64.)

### Secure Boot (asked separately)

Installs `sbctl`, creates your keys, and signs kernels and bootloaders. Fedora
and Microsoft files are left alone. Keys are enrolled only if your firmware is in
Setup Mode and you say yes. You then turn Secure Boot on in the firmware.

Limit: Limine does not verify its config file or the file hashes here, because
the script does not run `limine enroll-config`.

### Extras

| # | What it changes |
|---|---|
| 1 | Installs MangoWM or Hyprland + greetd, disables GDM |
| 2 | Installs the CachyOS kernel (third-party COPR) |
| 3 | Installs sbctl and creates keys |
| 4 | Installs fish, replaces `~/.config/fish/config.fish` |
| 5 | Installs Starship + JetBrains Mono, replaces `~/.config/starship.toml` |
| 6 | Installs nano, replaces `/etc/nanorc` |
| 7 | Adds RPM Fusion, installs the NVIDIA driver, disables nouveau |
| 8 | Adds hooks `40-cachyos-akmods` and `89-copy-vmlinuz` |
| 9 | **Removes GNOME and GDM** |
| 10 | **Removes GRUB2, shim, `EFI/fedora` and the Fedora boot entry** |

## If something goes wrong

- New bootloader does not start: open the firmware boot menu and choose
  **Fedora** (works as long as you did not remove GRUB).
- Secure Boot refuses to start: turn Secure Boot off in the firmware, boot,
  then run `./install.sh --sign`.
- Check the current state any time: `./install.sh --status`.

## Options

Run `./install.sh --help`. `--dry-run` shows commands without running them.
