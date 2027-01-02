# Native Windows SMB end-to-end test. Run only on a disposable hosted runner.
param([string]$Binary = "$PSScriptRoot/../zig-out/bin/smbwebclient.exe")
$ErrorActionPreference = 'Stop'
if ($env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or $env:RUNNER_OS -ne 'Windows') {
    throw 'This suite requires a disposable GitHub-hosted Windows runner.'
}
$tag = [guid]::NewGuid().ToString('N').Substring(0, 10)
$root = Join-Path $env:RUNNER_TEMP "smb-e2e-$tag"
$data = Join-Path $root 'share'
$copyData = Join-Path $root 'dest'
$outside = Join-Path $data 'important'
$share = "sw$tag"
$copyShare = "${share}dst"
$alice = "swa$tag"
$bob = "swb$tag"
$accounts = @($alice, $bob) | ForEach-Object { "$env:COMPUTERNAME\$_" }
$password = @{}
$createdUsers = @()
$firewall = "smb-e2e-$tag"
$server = $transfer = $null
$shared = $copyShared = $ruleCreated = $false
$listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
$listener.Start()
$port = $listener.LocalEndpoint.Port
$listener.Stop()
$base = "http://127.0.0.1:$port"
$token = $null

function Require($Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}
function Api($Method, $Path, $Expected = 200, $Body = $null, $Auth = $script:token) {
    $request = @{ Uri = "$base/api/$Path"; Method = $Method; NoProxy = $true
        SkipHttpErrorCheck = $true; TimeoutSec = 30 }
    if ($Auth) { $request.Headers = @{ Authorization = "Bearer $Auth" } }
    if ($null -ne $Body) {
        $request.ContentType = 'application/json'
        $request.Body = ConvertTo-Json -InputObject $Body -Compress
    }
    $r = Invoke-WebRequest @request
    Require ($r.StatusCode -eq $Expected) "$Method $Path returned HTTP $($r.StatusCode), expected $Expected"
    if ($r.Content) { return ($r.Content | ConvertFrom-Json) }
}
function Login($User) {
    Api POST login 200 @{ server = '127.0.0.1'; domain = $env:COMPUTERNAME
        user = $User; password = $password[$User] } ''
}
function AssertHash($Path, $Hash) {
    Require ((Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -eq $Hash) "Hash mismatch: $Path"
}
function WaitState($Id, $Expected) {
    Require ($Id -match '^[0-9a-f]{32}$') 'Missing job identifier'
    $deadline = (Get-Date).AddSeconds(60)
    do {
        $job = Api GET "jobs?id=$Id"
        if ($job.state -in @('done', 'error', 'cancelled')) {
            Require ($job.state -eq $Expected) "Job returned $($job.state) (expected $Expected): $($job.error)"
            return
        }
        Start-Sleep -Milliseconds 100
    } while ((Get-Date) -lt $deadline)
    throw 'Job did not reach a terminal state'
}
function SetPrivateAcl($Path, $Users) {
    $grants = @('*S-1-5-32-544:(OI)(CI)F', '*S-1-5-18:(OI)(CI)F')
    $grants += @($Users | ForEach-Object { "$($_):(OI)(CI)M" })
    & icacls.exe $Path /inheritance:r /grant:r @grants | Out-Null
    Require ($LASTEXITCODE -eq 0) "ACL setup failed: $Path"
}

try {
    # Never open an inbound firewall exception. Block non-loopback SMB for
    # the test, even if the runner image has an existing allow rule.
    $rule = @{ Name = $firewall; DisplayName = $firewall; Direction = 'Inbound'; Action = 'Block'
        Protocol = 'TCP'; LocalPort = @(139,445) }
    New-NetFirewallRule @rule | Out-Null
    $ruleCreated = $true
    Start-Service LanmanServer
    foreach ($user in @($alice, $bob)) {
        $password[$user] = 'Aa1!' + [guid]::NewGuid().ToString('N')
        New-LocalUser -Name $user -Password (ConvertTo-SecureString $password[$user] -AsPlainText -Force) | Out-Null
        $createdUsers += $user
        $members = Get-LocalGroupMember -SID 'S-1-5-32-545'
        if ($members.Name -notcontains "$env:COMPUTERNAME\$user") {
            Add-LocalGroupMember -SID 'S-1-5-32-545' -Member "$env:COMPUTERNAME\$user"
        }
    }
    New-Item -ItemType Directory -Path $root,$data,$outside,$copyData | Out-Null
    SetPrivateAcl $root @()
    SetPrivateAcl $data $accounts
    New-SmbShare -Name $share -Path $data -ChangeAccess $accounts -CachingMode None | Out-Null
    $shared = $true
    SetPrivateAcl $copyData $accounts
    New-SmbShare -Name $copyShare -Path $copyData -ChangeAccess $accounts -CachingMode None | Out-Null
    $copyShared = $true
    Require ((Get-SmbShare -Name $share).Path -eq $data) 'Native Windows share missing'
    Require ((Get-Service LanmanServer).Status -eq 'Running') 'Windows SMB Server is not running'
    Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, BuildNumber | Format-List
    Get-SmbShare -Name $share | Select-Object Name, Path | Format-List

    $env:SMBWEBCLIENT_PORT = "$port"
    $env:SMBWEBCLIENT_TRASH_DIR = Join-Path $root 'trash'
    Remove-Item Env:SMBWEBCLIENT_LEGACY_SAFE_SHARES -ErrorAction SilentlyContinue
    $server = Start-Process -FilePath (Resolve-Path $Binary) -ArgumentList 'serve' -PassThru -RedirectStandardOutput "$root/server.out" -RedirectStandardError "$root/server.err"
    $ready = $false
    for ($i = 0; $i -lt 50; $i++) {
        try {
            $ready = (Invoke-WebRequest -Uri "$base/" -NoProxy -TimeoutSec 2).StatusCode -eq 200
        } catch { Start-Sleep -Milliseconds 200 }
        if ($ready) { break }
        Require (-not $server.HasExited) 'smbwebclient exited during startup'
    }
    Require $ready 'HTTP server did not start'
    $login = Login $alice
    Require ($login.shares.name -contains $share) 'Native share not enumerated'
    $token = $login.token
    $ownerToken = $token
    Require ($token -match '^[0-9a-f]{64}$') 'Missing login token'
    Write-Host 'PASS native authentication and share enumeration'

    # Keep an upload in flight to observe the actual libsmb2 session on the
    # native server; no Windows SMB-client mappings are used.
    $payload = "$root/payload.bin"
    $bytes = [byte[]]::new(1MB)
    [System.Security.Cryptography.RandomNumberGenerator]::Fill($bytes)
    [IO.File]::WriteAllBytes($payload, $bytes)
    $hash = (Get-FileHash $payload).Hash
    $curlArgs = @('--fail','--silent','--show-error','--max-time','40','--noproxy','*','--limit-rate','128k',
        '-H',('"Authorization: Bearer {0}"' -f $token),'--data-binary',('@"{0}"' -f $payload),
        "$base/api/upload?share=$share&name=payload.bin")
    $transfer = Start-Process curl.exe -PassThru -ArgumentList $curlArgs -RedirectStandardOutput "$root/upload.out" -RedirectStandardError "$root/upload.err"
    $session = $null
    while (-not $transfer.HasExited) {
        $open = Get-SmbOpenFile | Where-Object {
            $_.ClientUserName -eq $accounts[0] -and $_.Path -like "$data\.smbwebclient-tmp-*"
        } | Select-Object -First 1
        if ($open) {
            $session = Get-SmbSession -SessionId $open.SessionId -ErrorAction SilentlyContinue
            if ($session) { break }
        }
        Start-Sleep -Milliseconds 100
    }
    $transfer.WaitForExit()
    Require ($transfer.ExitCode -eq 0) 'Upload failed'
    Require ($session -and $session.Dialect -match '^[23]\.') 'Native SMB2/3 session not observed'
    Write-Host "PASS native SMB dialect $($session.Dialect)"
    AssertHash "$data/payload.bin" $hash
    Require ((Api GET "list?share=$share").entries.name -contains 'payload.bin') 'Uploaded file not listed'
    Invoke-WebRequest -Uri "$base/api/download?share=$share&path=payload.bin" -NoProxy -TimeoutSec 30 -Headers @{ Authorization = "Bearer $token" } -OutFile "$root/download.bin"
    AssertHash "$root/download.bin" $hash
    $null = Api POST rename 200 @{ share = $share; from = 'payload.bin'; to = 'renamed.bin' }
    Require (-not (Test-Path "$data/payload.bin")) 'Original file remains after rename'
    AssertHash "$data/renamed.bin" $hash
    Write-Host 'PASS upload, list, download, rename and NTFS hashes'

    $id = (Api POST delete 200 @{ share = $share; path = 'renamed.bin' }).id
    Require (-not (Test-Path "$data/renamed.bin")) 'Deleted file remains'
    Require ((Api GET "trash?share=$share").entries.id -contains $id) 'File missing from owner trash'
    $token = (Login $bob).token
    Require (-not ((Api GET "trash?share=$share").entries.id -contains $id)) 'Other user sees trash'
    $null = Api POST trash/restore 404 @{ share = $share; id = $id }
    $null = Api POST trash/purge 404 @{ share = $share; id = $id }
    $token = $ownerToken
    $null = Api POST trash/restore 200 @{ share = $share; id = $id }
    AssertHash "$data/renamed.bin" $hash
    $id = (Api POST delete 200 @{ share = $share; path = 'renamed.bin' }).id
    $null = Api POST trash/purge 200 @{ share = $share; id = $id }
    Require (-not ((Api GET "trash?share=$share").entries.id -contains $id)) 'Purged entry remains'
    Write-Host 'PASS recoverable files and trash isolation'

    $null = Api POST mkdir 200 @{ share = $share; path = 'tree' }
    $null = Api POST mkdir 200 @{ share = $share; path = 'tree/empty' }
    Copy-Item $payload "$data/tree/keep.bin"
    WaitState (Api POST delete 202 @{ share = $share; path = 'tree'; is_dir = $true }).job_id done
    Require (-not (Test-Path "$data/tree")) 'Deleted tree remains'
    $entry = (Api GET "trash?share=$share").entries | Where-Object original_path -eq 'tree'
    Require ($entry.is_dir -and $entry.id) 'Tree archive missing from trash'
    WaitState (Api POST trash/restore 202 @{ share = $share; id = $entry.id; is_dir = $true }).job_id done
    AssertHash "$data/tree/keep.bin" $hash
    Require (Test-Path "$data/tree/empty" -PathType Container) 'Empty directory lost'
    Require (-not ((Api GET "trash?share=$share").entries.id -contains $entry.id)) 'Restored tree remains in trash'
    Write-Host 'PASS recoverable directory without legacy share override'
    WaitState (Api POST copy 202 @{ from_share = $share; from_path = 'tree'; to_share = $copyShare; to_path = 'copied-tree' }).job_id done
    AssertHash "$copyData/copied-tree/keep.bin" $hash
    Require (Test-Path "$copyData/copied-tree/empty" -PathType Container) 'Empty directory lost during copy'
    AssertHash "$data/tree/keep.bin" $hash
    $null = Api POST rename 200 @{ share = $copyShare; from = 'copied-tree'; to = 'renamed-tree' }
    AssertHash "$copyData/renamed-tree/keep.bin" $hash
    $null = Api POST mkdir 200 @{ share = $copyShare; path = 'holder' }
    $null = Api POST rename 200 @{ share = $copyShare; from = 'renamed-tree'; to = 'holder/renamed-tree' }
    WaitState (Api POST delete 202 @{ share = $copyShare; path = 'holder/renamed-tree'; is_dir = $true }).job_id done
    $nested = (Api GET "trash?share=$copyShare").entries | Where-Object original_path -eq 'holder/renamed-tree'
    Require ($nested.is_dir -and $nested.id) 'Nested tree missing from trash'
    WaitState (Api POST trash/restore 202 @{ share = $copyShare; id = $nested.id; is_dir = $true }).job_id done
    AssertHash "$copyData/holder/renamed-tree/keep.bin" $hash
    Require (Test-Path "$copyData/holder/renamed-tree/empty" -PathType Container) 'Nested empty directory lost'
    Require (-not ((Api GET "trash?share=$copyShare").entries.id -contains $nested.id)) 'Restored nested tree remains in trash'
    Write-Host 'PASS cross-share directory copy, rename and nested restore'

    WaitState (Api POST copy 202 @{ from_share = $share; from_path = 'tree/keep.bin'; to_share = $share; to_path = 'same-file.bin' }).job_id done
    AssertHash "$data/same-file.bin" $hash
    WaitState (Api POST copy 202 @{ from_share = $share; from_path = 'tree'; to_share = $share; to_path = 'same-tree' }).job_id done
    AssertHash "$data/same-tree/keep.bin" $hash
    AssertHash "$data/tree/keep.bin" $hash
    Require (Test-Path "$data/same-tree/empty" -PathType Container) 'Same-share copy lost empty folder'
    $null = Api POST copy 409 @{ from_share = $share; from_path = 'tree'; to_share = $share; to_path = 'same-tree' }
    $null = Api POST copy 400 @{ from_share = $share; from_path = 'tree'; to_share = $share; to_path = 'TREE/empty/inside' }
    New-Item -ItemType Directory -Path "$data/Árbol" | Out-Null
    WaitState (Api POST copy 202 @{ from_share = $share; from_path = 'Árbol'; to_share = $share; to_path = 'árbol/inside' }).job_id error
    Require (-not (Test-Path "$data/Árbol/inside")) 'Unicode alias permitted self-copy'
    AssertHash "$data/same-tree/keep.bin" $hash
    Write-Host 'PASS same-share copies and self-copy rejection'

    New-Item -ItemType Directory -Path "$data/private" | Out-Null
    SetPrivateAcl "$data/private" @($accounts[0])
    Copy-Item $payload "$data/private/secret.bin"
    Require ((Api GET "list?share=$share&path=private").entries.name -contains 'secret.bin') 'Owner cannot access private folder'
    $token = (Login $bob).token
    $null = Api GET "download?share=$share&path=private/secret.bin" 403
    $null = Api POST delete 403 @{ share = $share; path = 'private/secret.bin' }
    AssertHash "$data/private/secret.bin" $hash
    $token = $ownerToken
    Write-Host 'PASS native NTFS access restrictions'

    Copy-Item $payload "$data/ads.bin"
    Set-Content -LiteralPath "$data/ads.bin" -Stream extra -Value 'alternate' -NoNewline
    $null = Api POST delete 409 @{ share = $share; path = 'ads.bin' }
    AssertHash "$data/ads.bin" $hash
    Require ((Get-Content -LiteralPath "$data/ads.bin" -Stream extra -Raw) -eq 'alternate') 'Named stream lost'
    SetPrivateAcl $outside @($accounts[0])
    Copy-Item $payload "$outside/keep.bin"
    # The target is writable by the deleting user, within the same share but
    # outside the tree being deleted. An ACL denial must not mask a link bug.
    $null = Api POST mkdir 200 @{ share = $share; path = 'important/modify-proof' }
    Require (Test-Path "$outside/modify-proof") 'Junction target is not writable'
    New-Item -ItemType Directory -Path "$data/links" | Out-Null
    New-Item -ItemType Junction -Path "$data/links/junction" -Target $outside | Out-Null
    WaitState (Api POST delete 202 @{ share = $share; path = 'links'; is_dir = $true }).job_id error
    AssertHash "$outside/keep.bin" $hash
    Require ((Get-Item -LiteralPath "$data/links/junction").Attributes -band [IO.FileAttributes]::ReparsePoint) 'Junction removed'
    Write-Host 'PASS alternate streams and junction target preserved'

    $null = Api POST logout 200 @{}
    $null = Api GET "list?share=$share" 401
    Write-Host 'PASS logout'
} catch {
    foreach ($log in @('server.err','upload.err')) {
        if (Test-Path "$root/$log") {
            $summary = Get-Content -LiteralPath "$root/$log" -Tail 30 | Out-String
            foreach ($secret in @($password.Values) + @($token, $ownerToken)) {
                if ($secret) { $summary = $summary.Replace($secret, '[redacted]') }
            }
            Write-Host "${log} diagnostics:"
            Write-Host $summary
        }
    }
    throw
} finally {
    if ($transfer -and -not $transfer.HasExited) { Stop-Process -Id $transfer.Id -Force }
    if ($server -and -not $server.HasExited) { Stop-Process -Id $server.Id -Force }
    if ($copyShared) { Remove-SmbShare -Name $copyShare -Force -ErrorAction Continue }
    if ($shared) { Remove-SmbShare -Name $share -Force -ErrorAction Continue }
    foreach ($user in $createdUsers) { Remove-LocalUser -Name $user -ErrorAction Continue }
    if (Test-Path "$data/links/junction") { [IO.Directory]::Delete("$data/links/junction") }
    if (Test-Path $root) { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction Continue }
    if ($ruleCreated) { Remove-NetFirewallRule -Name $firewall -ErrorAction Continue }
}
