#!/usr/bin/env bash
set -euo pipefail
umask 077
cd /home/ivan/monitor

k() { k3s kubectl "$@"; }
ingress_ip=$(k -n team get ingress app -o jsonpath='{.status.loadBalancer.ingress[0].ip}')
[[ $ingress_ip =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]
k -n kube-system expose deployment traefik --name=course-metrics --port=9100 --target-port=metrics \
    --dry-run=client -o yaml | k apply -f -
k -n team expose deployment app --name=app-probe --port=80 --target-port=5230 \
    --dry-run=client -o yaml | k apply -f -
k -n team create ingress app-probe --class=traefik --rule='app.lab/healthz=app-probe:80,tls=app-tls' \
    --dry-run=client -o yaml | k apply -f -
k -n team create serviceaccount course-metrics --dry-run=client -o yaml | k apply -f -
k create clusterrole course-node-metrics --verb=get --resource=nodes/metrics \
    --dry-run=client -o yaml | k apply -f -
k create clusterrolebinding course-node-metrics --clusterrole=course-node-metrics --serviceaccount=team:course-metrics \
    --dry-run=client -o yaml | k apply -f -
k auth can-i get nodes --subresource=metrics --as=system:serviceaccount:team:course-metrics
(k auth can-i get secrets -n team --as=system:serviceaccount:team:course-metrics || true) | grep -x no

traefik_ip=$(k -n kube-system get svc course-metrics -o jsonpath='{.spec.clusterIP}')
[[ $traefik_ip =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]
printf 'Ingress IP: %s; Traefik metrics: %s:9100\n' "$ingress_ip" "$traefik_ip"
install -m 644 /home/ivan/course-ca/ca.crt blackbox/ca.crt
install -m 644 /var/lib/rancher/k3s/server/tls/server-ca.crt prom/kubelet-ca.crt
secret=$(mktemp prom/token.XXXXXX)
trap 'rm -f -- "$secret"' EXIT
k -n team create token course-metrics --duration=8h > "$secret"
install -m 640 -o root -g 65534 "$secret" prom/token
sed "s/@@TRAEFIK_IP@@/$traefik_ip/" prom/prometheus.yml.tmpl > prom/prometheus.yml
chmod 644 prom/prometheus.yml

if ! test -s .env; then
    printf 'INGRESS_IP=%s\nGRAFANA_PASSWORD=%s\n' "$ingress_ip" "$(openssl rand -hex 24)" > .env
fi
chmod 600 .env
grep -Fxq "INGRESS_IP=$ingress_ip" .env
curl --noproxy '*' -fsS --retry 4 --retry-all-errors --max-time 5 \
    --resolve "app.lab:443:$ingress_ip" --cacert blackbox/ca.crt https://app.lab/healthz
printf '\n'
k -n team get ingress app app-probe
install -m 644 course-alert-receiver.service /etc/systemd/system/course-alert-receiver.service
touch notifications.log
chown ivan:ivan notifications.log
systemctl daemon-reload
systemctl enable --now course-alert-receiver.service
