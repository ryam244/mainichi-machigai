#!/bin/zsh
# 毎日間違い探し: TestFlight upload (SSH, permanent certificate route v2 pattern)
# - Reuses the permanent Apple Distribution cert in muse-signing.keychain-db.
# - Never creates/revokes certificates. Stops if the permanent identity cannot sign.
# - Profiles are cert-bound, so they are deleted and recreated every run (API, idempotent).
set -e
export PATH=/opt/homebrew/bin:/usr/local/bin:$PATH
cd "$(dirname "$0")"

TEAM_ID=BA8KQSTTMV
KEY_ID=927A223PAT
ISSUER=bf626dbd-020d-4e1c-a41e-abd8c1685e55
APP_ID_NUM=${APP_ID_NUM:?set APP_ID_NUM (numeric ASC app id)}
APP_BUNDLE=com.divme.machigai
KC="$HOME/Library/Keychains/muse-signing.keychain-db"
PROFILE_DIR="$HOME/Library/MobileDevice/Provisioning Profiles"
APP_PROFILE_NAME="Machigai App Store"
mkdir -p signing "$PROFILE_DIR" Scripts
[ -f Scripts/asc.py ] || cp "$HOME/workspace/shikaku-bansou/Scripts/asc.py" Scripts/ 2>/dev/null || true

asc() { python3 Scripts/asc.py "$@"; }

identity_hash() {
  security find-identity -v -p codesigning "$KC" 2>/dev/null \
    | grep "Apple Distribution" | head -1 | sed -E 's/.*([0-9A-F]{40}).*/\1/'
}
can_sign() {
  h=$(identity_hash)
  [ -n "$h" ] || return 1
  cp /bin/ls /tmp/.mg-sign-test 2>/dev/null || return 1
  /usr/bin/codesign --force --sign "$h" /tmp/.mg-sign-test 2>/dev/null
  rc=$?
  rm -f /tmp/.mg-sign-test
  return $rc
}

KP=$(cat "$HOME/.signing/keychain.pass")
security unlock-keychain -p "$KP" "$KC"
unset KP
security list-keychains -d user -s "$KC" $(security list-keychains -d user | tr -d '"') >/dev/null 2>&1 || true
if can_sign; then
  echo "== permanent distribution identity OK =="
else
  echo "STOP: permanent identity cannot sign. Not creating/revoking any certificate."
  exit 6
fi

HASH=$(identity_hash)
asc GET "/v1/certificates?filter[certificateType]=DISTRIBUTION&limit=20" > /tmp/mg-certs.json
CERT_ID=""
for cid in $(jq -r '.data[].id' /tmp/mg-certs.json); do
  asc GET "/v1/certificates/$cid" > /tmp/mg-cert-one.json
  jq -r .data.attributes.certificateContent /tmp/mg-cert-one.json | base64 -D > /tmp/mg-cert-one.cer
  FP=$(openssl x509 -inform DER -in /tmp/mg-cert-one.cer -noout -fingerprint -sha1 | sed 's/.*=//; s/://g')
  if [ "$FP" = "$HASH" ]; then CERT_ID=$cid; break; fi
done
[ -n "$CERT_ID" ] || { echo "STOP: certificate id not identified"; exit 3; }
echo "CERT_ID=$CERT_ID"

bundle_id_of() {
  asc GET "/v1/bundleIds?filter[identifier]=$1&limit=10" \
    | jq -r --arg idf "$1" '.data[] | select(.attributes.identifier == $idf) | .id' | head -1
}
APP_BID_ID=$(bundle_id_of "$APP_BUNDLE")
if [ -z "$APP_BID_ID" ]; then
  jq -n --arg idf "$APP_BUNDLE" '{data:{type:"bundleIds",attributes:{identifier:$idf,name:"Machigai",platform:"IOS"}}}' > /tmp/mg-bid-req.json
  asc POST /v1/bundleIds /tmp/mg-bid-req.json > /tmp/mg-bid-resp.json
  APP_BID_ID=$(jq -r '.data.id // empty' /tmp/mg-bid-resp.json)
fi
echo "APP_BID_ID=$APP_BID_ID"

ensure_profile() {
  enc_name=${1// /%20}
  pid=$(asc GET "/v1/profiles?filter[name]=$enc_name&limit=1" | jq -r '.data[0].id // empty')
  if [ -n "$pid" ]; then
    old_uuid=$(asc GET "/v1/profiles/$pid" | jq -r '.data.attributes.uuid // empty')
    asc DELETE "/v1/profiles/$pid" > /dev/null || true
    [ -n "$old_uuid" ] && rm -f "$PROFILE_DIR/$old_uuid.mobileprovision"
    echo "deleted existing profile: $1"
  fi
  jq -n --arg name "$1" --arg bid "$2" --arg cert "$CERT_ID" \
    '{data:{type:"profiles",attributes:{name:$name,profileType:"IOS_APP_STORE"},relationships:{bundleId:{data:{type:"bundleIds",id:$bid}},certificates:{data:[{type:"certificates",id:$cert}]}}}}' \
    > /tmp/mg-profile-req.json
  if ! asc POST /v1/profiles /tmp/mg-profile-req.json > /tmp/mg-profile.json; then
    echo "profile creation failed ($1):"; cat /tmp/mg-profile.json; exit 5
  fi
  jq -r .data.attributes.profileContent /tmp/mg-profile.json | base64 -D > /tmp/mg-profile.mobileprovision
  uuid=$(security cms -D -i /tmp/mg-profile.mobileprovision | plutil -extract UUID raw -)
  cp /tmp/mg-profile.mobileprovision "$PROFILE_DIR/$uuid.mobileprovision"
  echo "profile installed: $1 (uuid: $uuid)"
}
ensure_profile "$APP_PROFILE_NAME" "$APP_BID_ID"

rm -rf /tmp/mg-archive.xcarchive /tmp/mg-export
xcodebuild -project Machigai.xcodeproj -scheme Machigai \
  -configuration Release -destination 'generic/platform=iOS' \
  -archivePath /tmp/mg-archive.xcarchive archive

xcodebuild -exportArchive -archivePath /tmp/mg-archive.xcarchive \
  -exportOptionsPlist ExportOptions.plist -exportPath /tmp/mg-export
IPA=$(ls /tmp/mg-export/*.ipa | head -1)
echo "IPA: $IPA"

mkdir -p "$HOME/.appstoreconnect/private_keys"
cp "$HOME/asc-keys/AuthKey_${KEY_ID}.p8" "$HOME/.appstoreconnect/private_keys/"
xcrun altool --upload-app -f "$IPA" -t ios --apiKey "$KEY_ID" --apiIssuer "$ISSUER"

echo "== build arrival / processing check =="
BUILD_ID=""
for i in $(seq 1 20); do
  asc GET "/v1/builds?filter[app]=$APP_ID_NUM&sort=-uploadedDate&limit=1" > /tmp/mg-builds.json
  state=$(jq -r '.data[0].attributes.processingState // empty' /tmp/mg-builds.json)
  BUILD_ID=$(jq -r '.data[0].id // empty' /tmp/mg-builds.json)
  echo "poll $i: state=$state id=$BUILD_ID"
  [ "$state" = "VALID" ] && break
  [ "$state" = "INVALID" ] && { echo "BUILD INVALID"; cat /tmp/mg-builds.json; exit 7; }
  sleep 30
done
jq '[.data[] | {version: .attributes.version, processingState: .attributes.processingState, uploadedDate: .attributes.uploadedDate}]' /tmp/mg-builds.json

echo "== internal group assignment =="
GROUP_ID=$(asc GET "/v1/apps/$APP_ID_NUM/betaGroups?limit=50" | jq -r '.data[] | select(.attributes.isInternalGroup == true) | .id' | head -1)
if [ -z "$GROUP_ID" ]; then
  jq -n '{data:{type:"betaGroups",attributes:{name:"Internal",isInternalGroup:true},relationships:{app:{data:{type:"apps",id:"'$APP_ID_NUM'"}}}}}' > /tmp/mg-group-req.json
  asc POST /v1/betaGroups /tmp/mg-group-req.json > /tmp/mg-group.json
  GROUP_ID=$(jq -r '.data.id // empty' /tmp/mg-group.json)
  echo "created internal group: $GROUP_ID"
fi
jq -n --arg bid "$BUILD_ID" '{data:[{type:"builds",id:$bid}]}' > /tmp/mg-assign-req.json
asc POST "/v1/betaGroups/$GROUP_ID/relationships/builds" /tmp/mg-assign-req.json > /tmp/mg-assign.json || true
echo "assigned build $BUILD_ID to group $GROUP_ID"
asc GET "/v1/betaGroups/$GROUP_ID/betaTesters?limit=50" | jq '[.data[] | {email: .attributes.email, state: .attributes.state}]'
echo "DONE: TestFlight upload + internal group assignment finished"
