# secret-tools

Shell-agnostic encrypted env-var secrets. Any sensitive value normally kept in an
exported environment variable (API tokens, keys, DB URLs) is:

1. **stored encrypted at rest** — one GPG file per secret under `~/.secrets/<NAME>.gpg`,
2. **never exported into the global shell environment**, and
3. **injected into the environment of only the command that needs it**, for that
   command's lifetime.

It's implemented as POSIX `/bin/sh` executables on `PATH` (not shell functions),
so it works identically from `sh`, `bash`, `zsh`, `fish`, scripts, Makefiles, and CI.

## Install

```sh
git clone <this-repo> ~/Development/secret-tools
~/Development/secret-tools/install.sh
exec $SHELL            # or open a new terminal
```

The installer is idempotent: it installs `gnupg`/`pinentry` if missing, sets up
gpg-agent passphrase caching (8h idle / 24h max), copies the tools into
`~/.local/bin`, and ensures that dir is on `PATH`.

## Usage

```sh
secret add STRIPE_API_KEY                       # store a secret (input hidden)
withsecret STRIPE_API_KEY -- stripe balance      # inject for one command only
withsecret DB_URL REDIS_URL -- ./migrate.sh      # multiple secrets, one run
bindsecret gh GH_TOKEN                           # PATH shim: gh self-injects forever
secret ls                                        # list stored secret names
secret rotate STRIPE_API_KEY                     # replace a value
secret rm STRIPE_API_KEY                         # delete one
```

| Tool | Purpose |
| ---- | ------- |
| `secret add\|rotate\|ls\|rm NAME` | manage the encrypted store |
| `withsecret NAME... -- cmd [args]` | run one command with secrets in its env |
| `bindsecret CMD NAME...` | write a PATH shim so `CMD` always self-injects |

## How it stays out of the global env

`withsecret` decrypts the named secrets, `export`s them, and `exec`s your command
in a process that ends when the command does — so the values live only in that
child's environment, and are passed via the environment (never as `argv`), so they
don't show up in `ps` / `/proc/<pid>/cmdline`. `bindsecret` writes a tiny `#!/bin/sh`
shim (e.g. `~/.local/bin/gh`) that runs the real binary under `withsecret`, so a
bound command auto-injects in **any** shell, not just an interactive one.

## Security model (read this)

- **Protects at rest:** secrets are encrypted on disk; safe against backups, cloud
  sync, accidental commits, a lost laptop. Decryption needs your GPG passphrase.
- **Does NOT protect at runtime:** while a command runs, its secret is in that
  process's environment — readable by that process and by root. `withsecret`
  shrinks exposure from "every tool in the session" to "one command," but code
  running as you *during* that command can still read it. For stronger isolation
  use an OS keyring or a per-command injector like `op run`.

## Bringing it to a new machine

The **tooling** is reproduced by running `install.sh`. The **secrets** are
encrypted to your GPG key, so to decrypt secrets copied from another machine you
need that same private key:

- **Same identity (recommended if the key also signs your git commits):**
  `gpg --export-secret-keys --armor <KEYID> > key.asc` on the old box (transfer
  securely), `gpg --import key.asc && shred -u key.asc` on the new one.
- **Fresh identity:** let `install.sh` generate a new key, then `secret add` each
  value again.

Migrate a secret already encrypted to your key without re-typing it:

```sh
gpg -q -d ~/.config/gh/token.gpg \
  | gpg -q --encrypt --recipient <KEYID> --output ~/.secrets/GH_TOKEN.gpg
chmod 600 ~/.secrets/GH_TOKEN.gpg
```

See [PROMPT.md](PROMPT.md) for a prompt that rebuilds this from scratch via an
AI agent if you don't have the repo handy.
