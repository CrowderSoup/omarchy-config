#!/bin/bash
# vpn.sh status | off | on <profile>
# Prints one word: off, home, home-full, at-home, no-answer or failed.
# "home" and "home-full" share one key and address, so only one may be up.

# The home server is the profile's DNS server, so no address lives in this repo.
server=$(nmcli -g ipv4.dns con show id home 2>/dev/null)
server=${server%%[, ]*}
profiles=(home home-full)
[[ -n ${VPN_TEST_PROFILE:-} ]] && profiles+=("$VPN_TEST_PROFILE")

active() {
  local up p
  up=$(nmcli -t -f NAME,TYPE con show --active)
  for p in "${profiles[@]}"; do
    grep -qxF "$p:wireguard" <<<"$up" && { echo "$p"; return 0; }
  done
  return 1
}

off() {
  local p
  while p=$(active); do
    nmcli -w 10 con down id "$p" >/dev/null 2>&1 || return 1
  done
}

case ${1:-} in
status) active || echo off ;;
off) off && echo off || echo failed ;;
on)
  profile=${2:-home}
  [[ " ${profiles[*]} " == *" $profile "* ]] || { echo failed; exit; }
  [[ -n $server ]] || { echo failed; exit; }
  off || { echo failed; exit; }
  # Only the home DNS knows vpn.home. If it answers without the VPN, we're home,
  # where the tunnel can't connect and would cut off the LAN.
  if [[ -z ${VPN_TEST_PROFILE:-} ]] &&
    timeout 4 getent ahostsv4 vpn.home 2>/dev/null | grep -q "^$server "; then
    echo at-home; exit
  fi
  nmcli -w 15 con up id "$profile" >/dev/null 2>&1 || { echo failed; exit; }
  # WireGuard reports "up" even when nobody answers, so ask the server.
  iface=$(nmcli -g connection.interface-name con show id "$profile")
  for _ in {1..10}; do
    ping -n -q -c1 -W1 -I "$iface" "$server" >/dev/null 2>&1 && { echo "$profile"; exit; }
    sleep 0.3
  done
  off && echo no-answer || echo failed
  ;;
*) echo failed; exit 2 ;;
esac
