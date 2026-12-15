#!/bin/sh
# A signer program for trustpin-cli --signer that signs with AWS KMS.
#
# Run the CLI with --signer-mode digest: KMS then signs the digest that the
# CLI computed, and the size of the configuration does not matter.
#
# The CLI gives one signing request, a JSON object, on standard input. This
# program prints the signature on standard output, in base64 (DER form), as
# KMS returns it.
#
# Configuration, in the environment:
#   TRUSTPIN_KMS_KEY_ES256   key ID or ARN of the KMS key for alg ES256
#                            (key spec ECC_NIST_P256, usage SIGN_VERIFY)
#   TRUSTPIN_KMS_KEY_ES512   key ID or ARN of the KMS key for alg ES512
#                            (key spec ECC_NIST_P521, usage SIGN_VERIFY)
# and the usual AWS credentials and region. The caller needs kms:Sign and
# kms:GetPublicKey on these keys.
#
# Needs: AWS CLI version 2, openssl, jq.
#
#   trustpin-cli projects sign <org-id> <project-id> \
#     --signer ./signer-aws-kms.sh --signer-mode digest
set -eu

request=$(cat)
field() { printf '%s' "$request" | jq -r "$1"; }

[ "$(field .request)" = "1" ] || { echo "signer: unknown request version" >&2; exit 1; }
if [ "$(field .sign)" != "digest" ]; then
  echo "signer: run trustpin-cli with --signer-mode digest" >&2
  exit 1
fi

alg=$(field .alg)
case "$alg" in
  ES256) key=${TRUSTPIN_KMS_KEY_ES256:?set TRUSTPIN_KMS_KEY_ES256}; algorithm=ECDSA_SHA_256 ;;
  ES512) key=${TRUSTPIN_KMS_KEY_ES512:?set TRUSTPIN_KMS_KEY_ES512}; algorithm=ECDSA_SHA_512 ;;
  *) echo "signer: unknown algorithm $alg" >&2; exit 1 ;;
esac

# Sign only with the key that the request names: the fingerprint is the
# SHA-256 of the public key in DER form, which KMS returns in base64.
fingerprint=$(aws kms get-public-key --key-id "$key" --output text --query PublicKey | openssl base64 -d -A | openssl dgst -sha256 -r | cut -d' ' -f1)
if [ "$fingerprint" != "$(field .fingerprint)" ]; then
  echo "signer: the KMS key is not the key that the request names" >&2
  exit 1
fi

# The digest of the request is base64url without padding. The AWS CLI takes
# standard base64 for a binary value.
digest=$(field .digest | tr '_-' '/+')
case $(( ${#digest} % 4 )) in
  2) digest="$digest==" ;;
  3) digest="$digest=" ;;
esac

aws kms sign --key-id "$key" --message "$digest" --message-type DIGEST \
  --signing-algorithm "$algorithm" --output text --query Signature
