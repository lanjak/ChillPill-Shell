#!/bin/bash
# Simulated WPA2-Enterprise access point "ChillTest-EAP" for the 802.1X live
# test (tests/live/enterprise-wifi.qml). Needs root through sudo, the
# mac80211_hwsim kernel module, NetworkManager with wpa_supplicant, openssl,
# and hostapd in PATH or in $HOSTAPD (the Arch package unpacked is enough).
#
#   eap-lab.sh up good|rogue [full]  start the AP; "full" sends the root too
#   eap-lab.sh down                   stop it and remove the radios
#
# Inner login: alice / secret-pass. Both chains name the server
# radius.chill.test; "rogue" has another root, to check that a pinned
# profile refuses it. The AP has no DHCP server: a pinned profile
# authenticates (wpa_supplicant logs EAP-SUCCESS), then waits for an address.
set -uo pipefail
HOSTAPD=${HOSTAPD:-$(command -v hostapd)}
STATE=${XDG_RUNTIME_DIR:-/tmp}/chillpill-eap-lab
NS=chillap
LOG=/tmp/chillpill-eap-lab-hostapd.log

make_chain() {  # make_chain NAME
  local n=$1 d=$STATE/pki ec=(-newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes)
  [ -f "$d/$n-chain.pem" ] && return
  mkdir -p "$d" && cd "$d" || exit 1
  openssl req -x509 "${ec[@]}" -keyout $n-root.key -out $n-root.pem -days 30 -subj "/O=$n/CN=$n Root CA" \
    -addext basicConstraints=critical,CA:true -addext keyUsage=critical,keyCertSign,cRLSign 2>/dev/null
  openssl req "${ec[@]}" -keyout $n-int.key -out $n-int.csr -subj "/O=$n/CN=$n Intermediate CA" 2>/dev/null
  openssl x509 -req -in $n-int.csr -CA $n-root.pem -CAkey $n-root.key -CAcreateserial -out $n-int.pem -days 30 \
    -extfile <(printf "basicConstraints=critical,CA:true,pathlen:0\nkeyUsage=critical,keyCertSign,cRLSign\nsubjectKeyIdentifier=hash\nauthorityKeyIdentifier=keyid\n") 2>/dev/null
  openssl req "${ec[@]}" -keyout $n-server.key -out $n-server.csr -subj "/O=$n/CN=radius.chill.test" 2>/dev/null
  openssl x509 -req -in $n-server.csr -CA $n-int.pem -CAkey $n-int.key -CAcreateserial -out $n-server.pem -days 30 \
    -extfile <(printf "basicConstraints=CA:false\nextendedKeyUsage=serverAuth\nauthorityKeyIdentifier=keyid\nsubjectAltName=DNS:radius.chill.test\n") 2>/dev/null
  cat $n-server.pem $n-int.pem > $n-chain.pem
  cat $n-server.pem $n-int.pem $n-root.pem > $n-fullchain.pem
  cd - >/dev/null || exit 1
}

case "${1:-}" in
up)
  [ -x "$HOSTAPD" ] || { echo "hostapd not found: set HOSTAPD" >&2; exit 1; }
  kind=${2:?good or rogue}; make_chain "$kind"
  chain=$STATE/pki/$kind-chain.pem; [ "${3:-}" = full ] && chain=$STATE/pki/$kind-fullchain.pem
  printf '*\tPEAP,TTLS\n"alice"\tMSCHAPV2,TTLS-MSCHAPV2,TTLS-PAP,GTC\t"secret-pass"\t[2]\n' > "$STATE/eap_users"
  lsmod | grep -q '^mac80211_hwsim' || { sudo modprobe mac80211_hwsim radios=2 || exit 1; sleep 1; }
  ip netns list | grep -q "^$NS" || sudo ip netns add $NS
  # the AP radio goes into its own namespace, so NetworkManager never sees it
  if ! sudo ip netns exec $NS iw dev | grep -q Interface; then
    ap_phy=$(for p in /sys/class/ieee80211/*; do
      [ "$(basename "$(readlink -f "$p/device/driver")")" = mac80211_hwsim ] && basename "$p"; done | sort -V | tail -1)
    sudo iw phy "$ap_phy" set netns name $NS || exit 1
  fi
  ap_if=$(sudo ip netns exec $NS iw dev | awk '/Interface/{print $2; exit}')
  cat > "$STATE/hostapd.conf" <<CONF
interface=$ap_if
driver=nl80211
ssid=ChillTest-EAP
hw_mode=g
channel=6
auth_algs=1
wpa=2
wpa_key_mgmt=WPA-EAP
rsn_pairwise=CCMP
ieee8021x=1
eap_server=1
eap_user_file=$STATE/eap_users
server_cert=$chain
private_key=$STATE/pki/$kind-server.key
CONF
  sudo pkill -f "$STATE/hostapd.conf"; sleep 0.5
  sudo sh -c "ip netns exec $NS '$HOSTAPD' -dd '$STATE/hostapd.conf' > $LOG 2>&1 &"
  sleep 2; sudo grep -q AP-ENABLED $LOG || { sudo tail -20 $LOG; exit 1; }
  echo "ChillTest-EAP up ($(basename "$chain")), hostapd log: $LOG";;
down)
  sudo pkill -f "$STATE/hostapd.conf"
  sudo ip netns del $NS 2>/dev/null
  sleep 0.5; sudo modprobe -r mac80211_hwsim && echo "lab down";;
*) sed -n '2,15p' "$0"; exit 2;;
esac
