# Reproduction prompt

Paste this to Claude Code (or any agent) on a new machine to recreate the system.
If you have this repo, prefer running `install.sh` — the prompt is the fallback.

```
TASK: Reproduce my shell-agnostic "encrypted env-var secrets" system on this machine.

GOAL: Any sensitive value normally kept in an exported env var (API tokens, keys,
DB URLs) must be (a) stored encrypted at rest, (b) never exported into the global
shell env, (c) injected into the environment of ONLY the command that needs it,
for that command's lifetime. It must work from any shell (sh/bash/zsh/fish),
scripts, Makefiles, and CI — so implement it as EXECUTABLES on PATH, never shell
functions/aliases.

GPG KEY (first): if my private key is already here (`gpg --list-secret-keys`
shows it), use it. Otherwise ask whether to (A) import my existing key
(`gpg --import key.asc`) or (B) generate a fresh ed25519 cert/sign key + cv25519
encrypt subkey. NOTE: secrets copied from another machine decrypt only with the
SAME key — prefer (A) if I'm bringing secrets over.

INSTALL (idempotent):
1. Ensure gnupg + a pinentry are installed.
2. ~/.gnupg/gpg-agent.conf: `pinentry-program <pinentry-curses|pinentry-mac>`,
   `default-cache-ttl 28800`, `max-cache-ttl 86400`; then `gpgconf --kill gpg-agent`.
3. Create ~/.secrets (mode 700).
4. Install three POSIX /bin/sh executables in ~/.local/bin (chmod +x):
   - `withsecret NAME... -- cmd [args]`: export GPG_TTY; for each NAME do
     val=$(gpg -q -d ~/.secrets/NAME.gpg); export NAME=$val (via env, never argv);
     then `exec "$@"`. Error if any secret can't be decrypted.
   - `secret add|rotate|ls|rm NAME`: add/rotate reads the value with echo OFF
     (stty -echo) and `gpg --encrypt --recipient <my-key> --output
     ~/.secrets/NAME.gpg` (chmod 600); ls lists names; rm deletes one.
   - `bindsecret CMD NAME...`: resolve the REAL CMD on PATH (excluding ~/.local/bin
     to avoid recursion) and write a `#!/bin/sh` shim at ~/.local/bin/CMD:
     `exec withsecret NAME... -- "<realpath>" "$@"`.
5. Ensure ~/.local/bin is on PATH and PRECEDES the system bin dirs (so shims
   shadow real commands). Add to ~/.profile and ~/.zshrc if missing; for fish,
   tell me to run `fish_add_path ~/.local/bin`.

MIGRATE AN EXISTING SECRET (no re-typing): if a value is already GPG-encrypted to
my key elsewhere, re-encrypt it in one pipe, e.g. the gh token:
   gpg -q -d ~/.config/gh/token.gpg | gpg -q --encrypt --recipient <my-key> \
     --output ~/.secrets/GH_TOKEN.gpg && chmod 600 ~/.secrets/GH_TOKEN.gpg

CONSTRAINTS: no plaintext secret ever written to disk or any rc file; nothing
exported into the global interactive env; idempotent (no duplicate rc lines,
never overwrite a secret without confirming).

VERIFY:
- `secret add TESTKEY` then `withsecret TESTKEY -- printenv TESTKEY` prints it.
- `withsecret TESTKEY -- true` from bash AND zsh leaves TESTKEY unset afterward.
- fresh shell: `env | grep -i TESTKEY` is empty.
- `bindsecret <tool> NAME` makes `<tool>` self-inject in bash and zsh.
Then `secret rm TESTKEY`.

SHORTCUT: I may already carry this as install.sh — if present, run it verbatim
instead of rebuilding from the spec; only reconstruct if it's unavailable.
```
