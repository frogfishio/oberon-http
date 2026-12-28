#!/bin/sh
# judge.sh PROGRAM FOLDER: HTTP.Client against s_server of OpenSSL 3 or 4. Without it nothing is judged.
# It is taken from Homebrew, or from the path elsewhere; OPENSSL names another one. LibreSSL, as macOS has it, is refused.
program=${1:?program missing}; folder=${2:?folder missing}/openssl
tool=${OPENSSL:-/opt/homebrew/bin/openssl}
[ -x "$tool" ] || tool=$(command -v openssl)
have=$("${tool:-openssl}" version 2>/dev/null) || have="no openssl"
case $have in "OpenSSL 3."*|"OpenSSL 4."*) ;; *) echo "not available here: OpenSSL 3 or 4, only ${have%% (*}. Nothing was compared." >&2; exit 1 ;; esac
echo "with $have"
"$program" "$folder" "$tool"
