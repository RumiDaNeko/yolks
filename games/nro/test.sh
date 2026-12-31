#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
bash -n start.sh
bash -n slots.sh
python3 -m json.tool egg-nro-shared.json >/dev/null
source slots.sh
log(){ echo "$*"; }
java(){ exec sleep 10; }
root=$PWD jar=game.jar count=4 heap=160
trap 'command_slot halt' EXIT
command_slot 'auto 5'
[[ -z ${slots[1]:-} ]]
command_slot 'auto 2'
pid=${slots[1]}
command_slot auto
[[ ${slots[1]} == "$pid" ]]
command_slot stats
command_slot halt
wait "$pid" || true
check_slots
[[ -z ${slots[1]:-} ]]
