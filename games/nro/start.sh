#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
cd /home/container
export HOME=/home/container DISPLAY=:99
export TZ="${TZ:-UTC}"
die() { printf '[CloudCode] ERROR: %s\n' "$*" >&2; exit 1; }
log() { printf '[CloudCode] %s\n' "$*"; }
jar="${GAME_JAR:-game.jar}"
heap="${JAVA_HEAP_MB:-160}"
port="${SERVER_PORT:-8080}"
[[ "$jar" =~ ^[[:alnum:]_][[:alnum:]_.-]*\.jar$ && "${#jar}" -le 128 ]] || die "GAME_JAR must be a simple .jar filename."
[[ -f "./$jar" ]] || die "Upload $jar via Files / SFTP, then start again."
[[ "$heap" =~ ^[1-9][0-9]{1,3}$ ]] && (( heap >= 32 && heap <= 512 )) || die "JAVA_HEAP_MB must be 32-512."
[[ "$port" =~ ^[1-9][0-9]{0,4}$ ]] && (( port >= 1024 && port <= 65535 )) || die "Allocation port must be 1024-65535."
root=$HOME
count=${SLOT_COUNT:-4}
[[ $count =~ ^[1-8]$ ]] || die "SLOT_COUNT must be 1-8"
source /opt/cloudcode/slots.sh
if [[ ${SERVER_MEMORY:-} =~ ^[0-9]{1,8}$ ]] && (( 10#$SERVER_MEMORY > 0 )); then
    (( heap < 10#$SERVER_MEMORY )) || die "Total heap caps leave no room for desktop/native memory"
    if (( 160 + heap + count * 16 > 10#$SERVER_MEMORY )); then log "Low RAM margin. Monitor stats or reduce SLOT_COUNT."; fi
fi
# Credentials persist on this server volume; never print them.
if [[ ! -e web-password.txt ]]; then
    od -An -N24 -tx1 /dev/urandom | tr -d ' \n' > web-password.txt
    printf '\n' >> web-password.txt
fi
chmod 600 web-password.txt
password="$(cat web-password.txt)"
[[ "$password" =~ ^[A-Za-z0-9_-]{16,64}$ ]] || die "web-password.txt must contain 16-64 letters, digits, underscores or hyphens."
run="$(mktemp -d /tmp/cloudcode.XXXXXXXX)"
pids=()
cleanup() {
    trap - TERM INT EXIT
    pids+=("${slots[@]}")
    if (( ${#pids[@]} )); then
        kill "${pids[@]}" 2>/dev/null || true
        for _ in {1..20}; do
            local alive=0
            for pid in "${pids[@]}"; do kill -0 "$pid" 2>/dev/null && alive=1; done
            (( alive )) || break
            sleep 0.1
        done
        kill -KILL "${pids[@]}" 2>/dev/null || true
        wait "${pids[@]}" 2>/dev/null || true
    fi
    rm -rf "$run"
}
trap cleanup EXIT
trap 'exit 0' TERM INT
child() { "$@" & pids+=("$!"); }
wait_for() {
    local label="$1"; shift
    for _ in {1..100}; do
        if "$@" >/dev/null 2>&1; then return 0; fi
        sleep 0.1
    done
    die "$label failed to become ready."
}
tcp_ready() { (echo > "/dev/tcp/127.0.0.1/$1") 2>/dev/null; }
vncport=15900
wsport=16080
[[ "$port" != "$vncport" ]] || vncport=15901
[[ "$port" != "$wsport" ]] || wsport=16081
export XDG_RUNTIME_DIR="$run"
# Separate private endpoints: only nginx listens on the allocation.
cols=$((count < 3 ? count : 3))
rows=$(((count + cols - 1) / cols))
screen="$((cols*300+40))x$((rows*440+30))x24"
child Xvfb "$DISPLAY" -screen 0 "$screen" -nolisten tcp -ac
wait_for Xvfb xdpyinfo -display "$DISPLAY"
child openbox
child x11vnc -display "$DISPLAY" -localhost -rfbport "$vncport" -nopw -forever -shared -wait 150 -defer 100 -nap -quiet
wait_for VNC tcp_ready "$vncport"
child websockify "127.0.0.1:$wsport" "127.0.0.1:$vncport"
wait_for WebSocket tcp_ready "$wsport"
printf '%s\n' "$password" | htpasswd -Bic "$run/htpasswd" player >/dev/null
unset password
mkdir -p "$run"/{client_body,proxy,fastcgi,uwsgi,scgi}
cat > "$run/nginx.conf" <<NGINX
worker_processes 1;
pid $run/nginx.pid;
error_log stderr warn;
events { worker_connections 64; }
http {
    include /etc/nginx/mime.types;
    access_log off;
    client_body_temp_path $run/client_body;
    proxy_temp_path $run/proxy;
    fastcgi_temp_path $run/fastcgi;
    uwsgi_temp_path $run/uwsgi;
    scgi_temp_path $run/scgi;
    map \$http_upgrade \$connection_upgrade {
        default upgrade;
        '' close;
    }
    server {
        listen 0.0.0.0:$port;
        server_name _;
        absolute_redirect off;
        auth_basic "CloudCode Game Hosting";
        auth_basic_user_file $run/htpasswd;
        root /usr/share/novnc;
        location = / {
            return 302 /vnc.html?autoconnect=1&resize=scale&path=websockify;
        }
        location / {
            try_files \$uri \$uri/ =404;
        }
        location = /websockify {
            proxy_pass http://127.0.0.1:$wsport;
            proxy_http_version 1.1;
            proxy_set_header Upgrade \$http_upgrade;
            proxy_set_header Connection \$connection_upgrade;
            proxy_set_header Authorization "";
            proxy_set_header Host \$host;
            proxy_read_timeout 3600s;
            proxy_send_timeout 3600s;
            proxy_buffering off;
        }
    }
}
NGINX
nginx -t -p "$run/" -c "$run/nginx.conf"
child nginx -p "$run/" -c "$run/nginx.conf" -g 'daemon off;'
wait_for Web tcp_ready "$port"
if [[ ${AUTO_BOOT:-0} == 1 ]]; then command_slot auto; else log "Type auto or auto N to launch clients"; fi
for pid in "${pids[@]}"; do kill -0 "$pid" 2>/dev/null || die "A required process exited during startup; see logs."; done
log "CloudCode web console ready"
log "Allocation port: $port | username: player | password: web-password.txt"
log "Use the HTTPS reverse proxy URL provided by your hosting administrator."
# Poll Pterodactyl console for its stop command and monitor all child processes.
while true; do
    for pid in "${pids[@]}"; do kill -0 "$pid" 2>/dev/null || die "A required process exited; see logs."; done
    check_slots
    if read -r -t 2 line; then
        command_slot "${line%$'\r'}"
    else sleep .3; fi
done
