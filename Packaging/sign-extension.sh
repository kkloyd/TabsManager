#!/bin/zsh
# Signs the Firefox/Zen extension on addons.mozilla.org as "unlisted": Mozilla signs it,
# but it is not published in the add-on store. Firefox and Zen keep only signed add-ons.
#
# Needs API credentials from https://addons.mozilla.org/developers/addon/api/key/
#   AMO_JWT_ISSUER=user:… AMO_JWT_SECRET=… Packaging/sign-extension.sh
# The signed .xpi lands in BrowserExtension/dist. Raise "version" in manifest.json first
# when the extension changed: AMO refuses to sign the same version twice.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${AMO_JWT_ISSUER:?Set AMO_JWT_ISSUER (the JWT issuer from addons.mozilla.org)}"
: "${AMO_JWT_SECRET:?Set AMO_JWT_SECRET (the JWT secret from addons.mozilla.org)}"
npx --yes web-ext@10.8.0 sign \
  --source-dir BrowserExtension/firefox \
  --artifacts-dir BrowserExtension/dist \
  --channel unlisted \
  --api-key "$AMO_JWT_ISSUER" \
  --api-secret "$AMO_JWT_SECRET"
