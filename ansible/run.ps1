param([Parameter(Mandatory)] [string] $AnsibleCommand)

$ErrorActionPreference = 'Stop'
$knownHosts = Join-Path (Split-Path $PSScriptRoot) 'known_hosts'
$privateKey = Join-Path $env:USERPROFILE '.ssh\id_ed25519_devops'
$publicKey = "$privateKey.pub"
$shell = 'install -m 600 /run/private-key /tmp/course-key; ' +
    'export ANSIBLE_PRIVATE_KEY_FILE=/tmp/course-key ANSIBLE_NOCOLOR=1; ' +
    'export ANSIBLE_SSH_COMMON_ARGS="-o UserKnownHostsFile=/run/known-hosts -o HostKeyAlias=[127.0.0.1]:2223 -o StrictHostKeyChecking=yes"; ' +
    $AnsibleCommand
docker run --rm `
    --mount "type=bind,source=$PSScriptRoot,target=/work,readonly" `
    --mount "type=bind,source=$privateKey,target=/run/private-key,readonly" `
    --mount "type=bind,source=$publicKey,target=/run/public-key,readonly" `
    --mount "type=bind,source=$knownHosts,target=/run/known-hosts,readonly" `
    course-ansible:5 bash -ceu $shell
exit $LASTEXITCODE
