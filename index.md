---
layout: home
title: Home
nav_order: 1
---

# wardn

**wardn is now part of [valt](/valt/).** valt's `bitwarden` backup source backs up and restores
[Bitwarden](https://bitwarden.com/) vaults, attachments included, as wardn did: see
[Bitwarden](https://github.com/phoggy/valt#bitwarden) in valt's README.

## Switching to valt

| wardn                       | valt                                                                         |
|-----------------------------|------------------------------------------------------------------------------|
| `wardn backup`              | `valt backup bitwarden`, plus any other sources, e.g. `2fas`                 |
| `wardn restore BACKUP_FILE` | `valt restore BACKUP_FILE`                                                   |
| `-b BACKUP_DIR`             | `-o BACKUP_DIR`                                                              |
| `-p PREFIX`                 | `-n PREFIX-backup`                                                           |
| `-u URL`                    | backup: a setting valt asks for once; restore: `VALT_BITWARDEN_SERVER=URL`   |
| `WARDN_BACKUP_DIR`          | `VALT_BACKUP_DIR`                                                            |
| `WARDN_BACKUP_PREFIX`       | `VALT_BACKUP_NAME`                                                           |
| `WARDN_CLIENT_EMAIL`        | `VALT_BITWARDEN_EMAIL`                                                       |
| `WARDN_SERVER_URL`          | backup: a setting valt asks for once; restore: `VALT_BITWARDEN_SERVER`       |

`-i`, `-r`, `-R`, `--no-self`, `-z` and `-y` are the same. The last version of wardn shows the valt command for a wardn
command, then stops.

Backups made with wardn 0.3 are valt backups: `valt restore` restores them. A backup made with wardn 0.2 or earlier
restores with wardn 0.3.2, with only [Nix](https://nixos.org/download/) installed (and, on macOS, the Bitwarden CLI):

```bash
nix run github:phoggy/wardn/v0.3.2#restore -- restore BACKUP_FILE -i KEY_FILE
```

## Uninstalling

Once you have switched to valt, remove wardn:

```bash
brew uninstall wardn               # if installed with Homebrew; valt stays installed
nix profile remove wardn           # if installed with Nix; then: nix profile add github:phoggy/valt
```
