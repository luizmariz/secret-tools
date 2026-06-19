#!/usr/bin/env bash
# install.sh — install the shell-agnostic encrypted-secret tools on this machine.
# Idempotent. Installs gnupg/pinentry if missing, configures gpg-agent caching,
# copies bin/* to ~/.local/bin, and ensures that dir is on PATH.
set -eu

SELF_DIR=$(cd "$(dirname "$0")" && pwd)
BIN_DIR="${SECRET_BIN_DIR:-$HOME/.local/bin}"
SECRETS_DIR="${SECRETS_DIR:-$HOME/.secrets}"
AGENT_CONF="$HOME/.gnupg/gpg-agent.conf"

say()  { printf '==> %s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

# 1) Dependencies -------------------------------------------------------------
if ! have gpg; then
  say "Installing gnupg + pinentry"
  if   have apt;    then sudo apt update && sudo apt install -y gnupg pinentry-curses
  elif have dnf;    then sudo dnf install -y gnupg2 pinentry
  elif have pacman; then sudo pacman -S --noconfirm gnupg pinentry
  elif have brew;   then brew install gnupg pinentry-mac
  else echo "Install gnupg + pinentry manually, then re-run." >&2; exit 1
  fi
fi
pin="$(command -v pinentry-curses || command -v pinentry-mac || command -v pinentry || true)"

# 2) GPG key (optional bootstrap) ---------------------------------------------
if ! gpg --list-secret-keys --with-colons 2>/dev/null | grep -q '^sec:'; then
  say "No GPG secret key found"
  read -r -p "Generate a new ed25519 key now? [Y/n] " a
  if [ "${a:-Y}" != n ] && [ "${a:-Y}" != N ]; then
    read -r -p "  Name:  " n; read -r -p "  Email: " e
    gpg --quick-generate-key "$n <$e>" ed25519 cert,sign 0
    fpr="$(gpg --list-secret-keys --with-colons | awk -F: '/^fpr:/{print $10; exit}')"
    gpg --quick-add-key "$fpr" cv25519 encrypt 0
  else
    echo "Import your key (gpg --import key.asc) then re-run if bringing secrets over." >&2
  fi
fi

# 3) gpg-agent cache + pinentry (prompt at most once per 8h) ------------------
say "Configuring gpg-agent"
mkdir -p "$HOME/.gnupg"; chmod 700 "$HOME/.gnupg"; touch "$AGENT_CONF"
ensure_key() { grep -qE "^$1 " "$AGENT_CONF" || printf '%s %s\n' "$1" "$2" >> "$AGENT_CONF"; }
[ -n "$pin" ] && { grep -qE '^pinentry-program ' "$AGENT_CONF" || printf 'pinentry-program %s\n' "$pin" >> "$AGENT_CONF"; }
ensure_key default-cache-ttl 28800
ensure_key max-cache-ttl   86400
gpgconf --kill gpg-agent || true

# 4) Install the executables --------------------------------------------------
say "Installing tools -> $BIN_DIR"
mkdir -p "$BIN_DIR" "$SECRETS_DIR"; chmod 700 "$SECRETS_DIR"
for t in withsecret secret bindsecret; do
  install -m 0755 "$SELF_DIR/bin/$t" "$BIN_DIR/$t"
done

# 5) Ensure BIN_DIR is on PATH ------------------------------------------------
case ":$PATH:" in
  *":$BIN_DIR:"*) say "$BIN_DIR already on PATH" ;;
  *)
    say "Adding $BIN_DIR to PATH (login + zsh; fish noted)"
    line="export PATH=\"$BIN_DIR:\$PATH\""
    for rc in "$HOME/.profile" "$HOME/.zshrc"; do
      [ -e "$rc" ] || continue
      grep -qF "$BIN_DIR" "$rc" || printf '\n%s\n' "$line" >> "$rc"
    done
    have fish && echo "  fish: run  fish_add_path $BIN_DIR"
    ;;
esac

cat <<EOF

Installed. Open a new shell (or run 'hash -r'), then:
  secret add GH_TOKEN                       # store (hidden, encrypted at rest)
  withsecret GH_TOKEN -- gh auth status     # inject for one command
  bindsecret gh GH_TOKEN                     # PATH shim: gh self-injects forever
  secret ls
Verify nothing leaks:  env | grep -i token  # -> empty
EOF
