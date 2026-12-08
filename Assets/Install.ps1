# Megumin standalone installer. Uses only Windows built-in PowerShell/.NET.
# Copies precompiled files, edits selected localization fields and keeps backups.
param([ValidateSet('Install','Restore','Library')][string]$Mode='Install')
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$script:PackageRoot=Split-Path -Parent $PSScriptRoot
$script:Utf8=New-Object System.Text.UTF8Encoding($false)

function Get-Digest([byte[]]$Bytes) {
    $algorithm=[Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($algorithm.ComputeHash($Bytes))).Replace('-','').ToLowerInvariant() }
    finally { $algorithm.Dispose() }
}
function Read-Json([string]$Path) { return [IO.File]::ReadAllText($Path,[Text.Encoding]::UTF8) | ConvertFrom-Json }
function Safe-Path([string]$Root,[string]$Relative) {
    $base=[IO.Path]::GetFullPath($Root).TrimEnd('\','/')+'\'
    $full=[IO.Path]::GetFullPath([IO.Path]::Combine($base,$Relative))
    if (-not $full.StartsWith($base,[StringComparison]::OrdinalIgnoreCase)) { throw '资源路径不安全，已停止。' }
    return $full
}
function Write-Atomic([string]$Path,[byte[]]$Bytes) {
    $temp=$Path+'.mod-'+[guid]::NewGuid().ToString('N')
    try {
        [IO.File]::WriteAllBytes($temp,$Bytes)
        if ([IO.File]::Exists($Path)) { [IO.File]::Replace($temp,$Path,[NullString]::Value) }
        else { [IO.File]::Move($temp,$Path) }
    } finally { if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) } }
}
function Write-Json([string]$Path,$Value) { Write-Atomic $Path ($script:Utf8.GetBytes(($Value | ConvertTo-Json -Depth 100))) }
function Assert-GameClosed {
    if (Get-Process -Name LimbusCompany -ErrorAction SilentlyContinue) { throw '请先正常退出边狱公司。' }
}
function New-Change([string]$Path,[byte[]]$Before,[byte[]]$After) {
    return [pscustomobject]@{Path=$Path;Before=$Before;After=$After}
}
function Get-TextChanges([string]$Root,[string]$Locale) {
    $payload=Read-Json (Safe-Path $Root 'Assets/Locale/megumin-text.json')
    foreach ($group in ($payload.patches | Group-Object file)) {
        $path=Safe-Path $Locale $group.Name
        $before=[IO.File]::ReadAllBytes($path)
        $doc=Read-Json $path
        $changed=$false
        foreach ($patch in $group.Group) {
            $matches=@($doc.dataList | Where-Object { [string]$_.id -ceq [string]$patch.id })
            if ($matches.Count -ne 1) { throw ('汉化版本不兼容，找不到唯一条目：'+$patch.id) }
            $parent=$matches[0]
            for ($i=0;$i -lt $patch.path.Count-1;$i++) {
                $key=$patch.path[$i]
                if ($key -is [string]) {
                    if ($null -eq $parent.PSObject.Properties[$key]) { throw '汉化字段不存在。' }
                    $parent=$parent.$key
                } else {
                    if ($key -lt 0 -or $key -ge $parent.Count) { throw '汉化数组结构不兼容。' }
                    $parent=$parent[[int]$key]
                }
            }
            if ($patch.path[0] -eq 'levelList' -and $parent.level -ne @(1,3,4)[[int]$patch.path[1]]) { throw '技能等级结构已变化，已停止。' }
            $field=[string]$patch.path[-1]
            if ($null -eq $parent.PSObject.Properties[$field] -or $parent.$field -isnot [string]) { throw '汉化字段格式不兼容。' }
            if ($parent.$field -cne $patch.after) { $parent.$field=$patch.after;$changed=$true }
        }
        if ($changed) { New-Change $path $before ($script:Utf8.GetBytes(($doc | ConvertTo-Json -Depth 100))) }
    }
}
function Get-Plan([string]$Root,[string]$Cache,[string]$Game,[bool]$Voice,[string]$Locale) {
    $manifest=Read-Json (Safe-Path $Root 'Assets/manifest.json')
    foreach ($row in $manifest.files) {
        if ($row.scope -eq 'audio' -and -not $Voice) { continue }
        if ($row.scope -eq 'cache') { $target=Safe-Path $Cache $row.relative }
        elseif ($row.scope -eq 'audio') { $target=Safe-Path $Game $row.relative }
        else { throw '未知资源类型。' }
        $before=[IO.File]::ReadAllBytes($target)
        $after=[IO.File]::ReadAllBytes((Safe-Path $Root $row.payload))
        if ((Get-Digest $after) -ne $row.sha256) { throw '安装包资源校验失败，请重新解压。' }
        if ((Get-Digest $before) -notin $row.allowed_before) { throw ('资源版本不匹配或已被其他模组修改，未安装：'+$target) }
        if ((Get-Digest $before) -ne $row.sha256) { New-Change $target $before $after }
    }
    if ($Locale) { Get-TextChanges $Root $Locale }
}
function Commit-Plan([string]$Root,[object[]]$Plan) {
    $backup=Join-Path $Root 'Backup'
    $journal=Join-Path $backup 'state.json'
    if (Test-Path -LiteralPath $backup) { throw '已有 Backup，请先用当时的卸载程序还原；不要删除备份。' }
    if ($Plan.Count -eq 0) { Write-Host '所有选中资源已是本包内容，没有需要写入的文件。';return }
    foreach ($item in $Plan) {
        if ((Get-Digest ([IO.File]::ReadAllBytes($item.Path))) -ne (Get-Digest $item.Before)) { throw '目标文件在准备期间发生变化，已停止。' }
    }
    [void][IO.Directory]::CreateDirectory($backup)
    $entries=@()
    for ($i=0;$i -lt $Plan.Count;$i++) {
        $item=$Plan[$i];$name="$i.bin"
        [IO.File]::WriteAllBytes((Join-Path $backup $name),$item.Before)
        $entries+=@{path=$item.Path;backup=$name;before=(Get-Digest $item.Before);after=(Get-Digest $item.After)}
    }
    $record=@{status='prepared';files=$entries}
    Write-Json $journal $record
    $written=New-Object 'System.Collections.Generic.List[object]'
    try {
        foreach ($item in $Plan) {
            if ((Get-Digest ([IO.File]::ReadAllBytes($item.Path))) -ne (Get-Digest $item.Before)) { throw '目标文件被其他程序修改，安装停止。' }
            Write-Atomic $item.Path $item.After
            $written.Add($item)
            if ((Get-Digest ([IO.File]::ReadAllBytes($item.Path))) -ne (Get-Digest $item.After)) { throw '写入校验失败。' }
        }
        $record.status='installed';Write-Json $journal $record
    } catch {
        $failure=$_
        for ($i=$written.Count-1;$i -ge 0;$i--) { Write-Atomic $written[$i].Path $written[$i].Before }
        $record.status='rolled_back';Write-Json $journal $record
        throw $failure
    }
}
function Restore-Package([string]$Root) {
    $backup=Join-Path $Root 'Backup';$journal=Join-Path $backup 'state.json'
    if (-not (Test-Path -LiteralPath $journal)) { throw '没有找到本包安装记录，请从当初安装时的文件夹卸载。' }
    $record=Read-Json $journal
    if ($record.status -notin @('installed','restore_pending')) { throw '没有可还原的成功安装记录。' }
    foreach ($item in $record.files) {
        $current=Get-Digest ([IO.File]::ReadAllBytes($item.path))
        if ($current -notin @($item.after,$item.before)) { throw ('安装后文件又被修改，请先还原后来安装的模组：'+$item.path) }
        if ((Get-Digest ([IO.File]::ReadAllBytes((Safe-Path $backup $item.backup)))) -ne $item.before) { throw '备份损坏，未执行还原。' }
    }
    $record.status='restore_pending';Write-Json $journal $record
    foreach ($item in $record.files) { Write-Atomic $item.path ([IO.File]::ReadAllBytes((Safe-Path $backup $item.backup))) }
    $record.status='restored';Write-Json $journal $record
    [IO.Directory]::Move($backup,(Join-Path $Root ('Backup-restored-'+[guid]::NewGuid().ToString('N').Substring(0,8))))
}
function Start-Installer {
    Assert-GameClosed
    if ($Mode -eq 'Restore') { Restore-Package $script:PackageRoot;Write-Host '卸载完成。';return }
    Write-Host '惠惠爆裂魔法 EGO | wind'
    $default=Join-Path $env:USERPROFILE 'AppData/LocalLow/Unity/ProjectMoon_LimbusCompany'
    $cache=(Read-Host "Unity 缓存目录，回车使用 $default").Trim().Trim('"')
    if (-not $cache) { $cache=$default }
    $game=(Read-Host 'Steam 游戏文件夹（包含 LimbusCompany.exe）').Trim().Trim('"')
    if (-not (Test-Path -LiteralPath (Join-Path $game 'LimbusCompany.exe'))) { throw '没有找到 LimbusCompany.exe。' }
    $locale=Join-Path $game 'LimbusCompany_Data/Lang/LLC_zh-CN'
    if (-not (Test-Path -LiteralPath $locale -PathType Container)) {
        $locale=(Read-Host '未找到 LLC_zh-CN，输入汉化目录或回车跳过中文文字').Trim().Trim('"')
    }
    if ($locale) { Write-Host '将一并安装惠惠中文名称和咏唱字幕。' }
    $voice=(Read-Host '同时安装咏唱语音？Y 安装，回车跳过').Trim() -in @('y','yes','是')
    $plan=@(Get-Plan $script:PackageRoot $cache $game $voice $locale)
    Write-Host ('待安装文件：'+$plan.Count+'。原文件将保存到 Backup。')
    if ((Read-Host '输入 Y 开始安装，回车取消').Trim() -notin @('y','yes','是')) { return }
    Assert-GameClosed
    Commit-Plan $script:PackageRoot $plan
    Write-Host '安装完成。请保留本文件夹及 Backup，以便卸载。'
}
if ($Mode -ne 'Library') {
    try { Start-Installer }
    catch { Write-Host ('操作未完成：'+$_.Exception.Message) -ForegroundColor Red;exit 1 }
}
