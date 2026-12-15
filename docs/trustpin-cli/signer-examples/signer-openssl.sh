#!/bin/sh
# A signer program for trustpin-cli --signer that signs with OpenSSL.
#
# It shows the protocol with keys in files. For a key in a KMS or an HSM,
# replace the two openssl commands that sign with the call of your service.
#
# The CLI gives one signing request, a JSON object, on standard input. This
# program prints the signature on standard output, in base64 (DER form).
#
# Configuration, in the environment:
#   TRUSTPIN_SIGNER_KEY_ES256   PEM file of the P-256 private key (for alg ES256)
#   TRUSTPIN_SIGNER_KEY_ES512   PEM file of the P-521 private key (for alg ES512)
#
# Needs: openssl 1.1.1 or later, jq.
#
#   trustpin-cli projects sign <org-id> <project-id> --signer ./signer-openssl.sh
set -eu

request=$(cat)
field() { printf '%s' "$request" | jq -r "$1"; }

# base64url without padding, to bytes
b64url_decode() {
  text=$(tr '_-' '/+')
  case $(( ${#text} % 4 )) in
    2) text="$text==" ;;
    3) text="$text=" ;;
  esac
  printf '%s' "$text" | openssl base64 -d -A
}

[ "$(field .request)" = "1" ] || { echo "signer: unknown request version" >&2; exit 1; }

alg=$(field .alg)
case "$alg" in
  ES256) key=${TRUSTPIN_SIGNER_KEY_ES256:?set TRUSTPIN_SIGNER_KEY_ES256}; hash=sha256 ;;
  ES512) key=${TRUSTPIN_SIGNER_KEY_ES512:?set TRUSTPIN_SIGNER_KEY_ES512}; hash=sha512 ;;
  *) echo "signer: unknown algorithm $alg" >&2; exit 1 ;;
esac

# Sign only with the key that the request names: the fingerprint is the
# SHA-256 of the public key in DER form (SubjectPublicKeyInfo).
fingerprint=$(openssl pkey -in "$key" -pubout -outform DER | openssl dgst -sha256 -r | cut -d' ' -f1)
if [ "$fingerprint" != "$(field .fingerprint)" ]; then
  echo "signer: the key file is not the key that the request names" >&2
  exit 1
fi

case "$(field .sign)" in
  message)
    # The program hashes the signing input itself.
    field .signing_input | b64url_decode | openssl dgst "-$hash" -sign "$key" | openssl base64 -A
    ;;
  digest)
    # The digest is signed as given. It must not be hashed again.
    field .digest | b64url_decode | openssl pkeyutl -sign -inkey "$key" | openssl base64 -A
    ;;
  *) echo "signer: unknown mode" >&2; exit 1 ;;
esac
echo
