# obsidian-gocryptfs-wrapper

Run Obsidian on a vault that is **encrypted at rest**, unlocked with a password
each session, and still syncs incrementally through any file-sync client
(Filen, Syncthing, Dropbox, rclone…).

The plaintext vault exists only as a FUSE mount while Obsidian is open. It is
never written to disk — not to `/tmp`, not anywhere.

```
~/filen-sync/vault.enc/     ciphertext, per-file, encrypted filenames  <- this is what syncs
        │  gocryptfs, unlocked with your password
        ▼
~/mnt/vault/                plaintext view, exists only while unlocked
```

## Why not an encrypted zip / LUKS container?

The obvious design is "extract an encrypted archive to `/tmp`, work, re-zip on
exit." It gives the same at-rest guarantee but behaves badly:

- **Every session re-uploads the entire vault.** One typo fix = full blob
  transfer. Your sync client's dedup and version history become useless.
- **Conflicts are catastrophic rather than granular.** Two machines produce two
  versions of one opaque blob. There is no merge — the losing side loses the
  whole session, not one note.
- **A crash loses everything since unlock**, because the only copy of your edits
  is the tmpfs plaintext.
- **`/tmp` is RAM.** It's capped (typically 50% of RAM), and under memory
  pressure the kernel swaps it out — so on a machine with an unencrypted swap
  partition, your decrypted notes get written to disk in the clear. That defeats
  the entire point.

gocryptfs streams 4 KB blocks on demand, so vault size is bounded by your disk,
not your RAM, and each note is an independent ciphertext file that syncs and
conflicts on its own.

**The tradeoff:** gocryptfs encrypts file contents and filenames, but leaks
*metadata* — file count, approximate sizes, directory tree shape, mtimes. A
single blob hides that too. If your threat model includes an adversary who
learns something from "this vault has 173 files in 15 folders," use a container
instead and accept the sync costs above.

## Requirements

`gocryptfs`, `rsync`, `obsidian`, and one of `kdialog` / `zenity` /
`systemd-ask-password`.

## Install

```sh
git clone https://github.com/voloch/obsidian-gocryptfs-wrapper
cd obsidian-gocryptfs-wrapper
./install.sh          # installs to ~/.local/bin, no root needed
```

## Setup

```sh
mkdir -p ~/filen-sync/vault.enc            # must exist and be empty
gocryptfs -init ~/filen-sync/vault.enc     # prompts twice, prints the master key
```

Run `-init` **in a real terminal**: gocryptfs suppresses the master key printout
when stdout isn't a TTY.

Point the tools at your paths via `~/.config/obsidian-vault/config`:

```sh
VAULT_CIPHER="$HOME/filen-sync/vault.enc"
VAULT_MOUNT="$HOME/mnt/vault"
```

### Your password is not the master key

gocryptfs generates a random 256-bit master key at init. That key encrypts your
files; your password never touches them:

```
password --scrypt--> KEK --decrypts--> master key --decrypts--> your files
                                    (stored encrypted in gocryptfs.conf)
```

Two consequences:

- **Changing the password is instant** — `gocryptfs -passwd <cipherdir>` re-wraps
  the master key, it does not re-encrypt your notes.
- **The master key is a password bypass.** `gocryptfs -masterkey=…` mounts the
  vault without the password *and without `gocryptfs.conf`*. It is your recovery
  path if that file is ever lost or corrupted, and it is full access to anyone
  who finds it. Store it offline. Never inside the synced folder.

## Migrating an existing vault

```sh
vault-migrate ~/path/to/plaintext-vault
```

Checksums the source, copies it in, and verifies every file with SHA-256 read
back **through** the encryption layer. The source is never modified or deleted —
removing it is your call, and until you do, your notes are still sitting in your
sync provider in plaintext.

## Usage

```sh
obsidian-vault      # prompt for password -> mount -> Obsidian -> unmount on exit
vault-lock          # force-unmount; names the blocking processes if busy
```

`install.sh` also adds an "Obsidian (Encrypted Vault)" launcher entry.

## Notes and gotchas

- **Don't run Obsidian against the same vault on two machines at once.** Nothing
  here does locking; concurrent edits mean sync conflicts.
- **`.obsidian/` will now sync even if your ignore rules exclude dotfiles**, since
  encrypted filenames never begin with a dot. Plugins and settings syncing is
  usually a win, but `workspace.json` will conflict occasionally.
- **Back up `gocryptfs.conf`.** Lose it *and* your master key and the vault is
  unrecoverable by design.
- The launcher retries `fusermount -u` for two minutes rather than forcing a lazy
  unmount, since Obsidian can outlive its launcher and a lazy unmount would
  detach the mount mid-write.
- If `-extpass` ever needs new arguments: gocryptfs splits a single `-extpass` on
  whitespace and never runs it through a shell, so **each argv element needs its
  own `-extpass` flag**. Quoting inside one flag silently passes literal quotes.

## Desktop support

Prompt selection keys off `XDG_CURRENT_DESKTOP`: `kdialog` on KDE/Plasma/LXQt,
`zenity` on GNOME/XFCE/Cinnamon/MATE/Budgie, falling back to whichever is
installed, then `systemd-ask-password` on a headless session.

Developed and tested on KDE Plasma (Wayland, Arch/CachyOS).

## License

MIT
