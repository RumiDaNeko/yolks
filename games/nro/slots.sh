declare -A slots=()
export MALLOC_ARENA_MAX=2
check_slots(){
    if [[ -n ${slots[1]:-} ]] && ! kill -0 "${slots[1]}" 2>/dev/null; then
        wait "${slots[1]}" 2>/dev/null || true
        unset 'slots[1]'
        log 'JVM exited. Use auto to relaunch.'
    fi
}
command_slot(){
    local cmd n extra f
    read -r cmd n extra <<< "$1"
    case "$cmd" in
    auto)
        n=${n:-$count}
        if [[ ! $n =~ ^[1-8]$ || -n $extra ]] || (( n > count )); then log "Use auto 1-$count"; return; fi
        if [[ -n ${slots[1]:-} ]]; then log 'Already running. Use halt before resizing.'; return; fi
        java -Xms8m -XX:MinHeapFreeRatio=15 -XX:MaxHeapFreeRatio=35 "-Xmx${heap}m" -XX:+UseSerialGC -XX:TieredStopAtLevel=1 -Djava.awt.headless=false -cp /opt/cloudcode Pool /opt/microemu/microemulator.jar "$root/$jar" "$n" &
        slots[1]=$!
        log "Launching $n clients in PID $! with shared heap $heap MiB"
        ;;
    halt)
        if [[ -n ${slots[1]:-} ]]; then kill "${slots[1]}" 2>/dev/null || true; fi ;;
    stats)
        if [[ -n ${slots[1]:-} ]]; then awk '/VmRSS:/{print "JVM RSS MiB", $2/1024}' "/proc/${slots[1]}/status" || true; else log 'JVM offline'; fi
        if [[ -r /proc/${slots[1]:-none}/smaps_rollup ]]; then
            awk '/^Pss:/{print "JVM PSS MiB", $2/1024}' "/proc/${slots[1]}/smaps_rollup" || true
        fi
        for f in /sys/fs/cgroup/memory.current /sys/fs/cgroup/memory/memory.usage_in_bytes; do
            if [[ -r $f ]]; then log "Cgroup MiB $(( $(cat "$f") / 1048576 ))"; break; fi
        done ;;
    stop|exit) exit 0 ;;
    *) log 'auto [N] | stats | halt | stop' ;;
    esac
}
