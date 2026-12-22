#!/usr/bin/env bash
# Sets up rbw (the Bitwarden client the search's Vault segment uses), in a terminal opened from the search: installs
# it, asks for your account's email (and a self-hosted server's address, if you use one), registers this device with
# bitwarden.com (it asks new devices for your account's API key) and logs in.
set -euo pipefail
trap 'echo; read -rp "Something went wrong (above). Press Enter to close"' ERR

echo "Bitwarden for the search"
echo
if ! command -v rbw >/dev/null; then
    echo "Installing rbw..."
    sudo dnf install -y rbw
    echo
fi

read -rp "Your Bitwarden email: " email
rbw config set email "$email"
rbw config set pinentry "$(dirname "$(readlink -f "$0")")/pinentry.py" # Asks in the shell's password drawer
read -rp "A self-hosted server's address (Enter for bitwarden.com): " url
if [[ -n "$url" ]]; then
    [[ "$url" == *://* ]] || url="https://$url" # rbw needs the scheme
    rbw config set base_url "${url%/}"
else
    rbw config unset base_url
    echo
    echo "bitwarden.com asks for your account's API key the first time (on the website: Settings, Security, Keys,"
    echo "View API key). The shell asks for its client_id and client_secret."
    rbw register || true # Already registered: carries on
fi
echo
echo "Logging in: the shell asks for your master password (and your 2FA code, if you use one)."
rbw login
rbw sync
echo
echo "Done. Your vault is in the search's Vault segment."
read -rp "Press Enter to close"
