#!/usr/bin/env bash
set -euo pipefail
umask 077

state=/run/course-monitor-replicas
k() { k3s kubectl -n team "$@"; }
case "${1:-}" in
    stop)
        test ! -e "$state"
        replicas=$(k get deployment app -o jsonpath='{.spec.replicas}')
        [[ $replicas =~ ^[1-9][0-9]*$ ]]
        printf '%s\n' "$replicas" > "$state"
        systemd-run --unit=course-monitor-recover --on-active=125s \
            --timer-property=AccuracySec=1s \
            /usr/local/bin/k3s kubectl -n team scale deployment/app --replicas="$replicas"
        printf 'STOP_UTC=%s\n' "$(date -u +%FT%T.%3NZ)"
        k scale deployment/app --replicas=0
        ;;
    restore)
        test -s "$state" || exit 0
        replicas=$(cat "$state")
        [[ $replicas =~ ^[1-9][0-9]*$ ]]
        printf 'RESTORE_REQUEST_UTC=%s\n' "$(date -u +%FT%T.%3NZ)"
        k scale deployment/app --replicas="$replicas"
        k rollout status deployment/app --timeout=150s
        systemctl stop course-monitor-recover.timer
        rm -f -- "$state"
        printf 'DEPLOYMENT_READY_UTC=%s\n' "$(date -u +%FT%T.%3NZ)"
        ;;
    *) exit 2 ;;
esac
