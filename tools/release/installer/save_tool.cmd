@echo off
setlocal DisableDelayedExpansion
set "NK2_TOOL=%~f0"
set "NK2_1=%~1"
set "NK2_2=%~2"
set "NK2_3=%~3"
set "NK2_4=%~4"
set "NK2_5=%~5"
set "NK2_6=%~6"
set "NK2_7=%~7"
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -STA -Command "$text=[IO.File]::ReadAllText($env:NK2_TOOL,[Text.Encoding]::UTF8); & ([scriptblock]::Create(($text -split '(?m)^#PS-BEGIN',2)[1]))"
exit /b %errorlevel%
#PS-BEGIN
# CMD 只读上方 ASCII 部分。参数通过环境传递，文件路径不拼进 PowerShell 源码。
$ErrorActionPreference = 'Stop'
$utf8 = [Text.UTF8Encoding]::new($false, $true)
$slotPattern = '(?:slot_(?:0[1-9]|10)|auto(?:_[1-3])?|suspend)'
$invalid = '不是有效的《大航海时代Ⅱ RE》存档备份包'
$saves = Join-Path $env:APPDATA 'Godot\app_userdata\NewKoukai2\saves'
$interactive = $true
$mode = 'merge'
$action = ''
$zipPath = ''

function Test-Save($path) {
    try {
        $json = [IO.File]::ReadAllText($path, $utf8)
        if (-not $json.TrimStart().StartsWith('{')) { return $false }
        $doc = ConvertFrom-Json -InputObject $json
        return ($doc.PSObject.Properties.Name -ccontains 'save_version' -and
                $doc.PSObject.Properties.Name -ccontains 'state' -and
                $null -ne $doc.save_version -and $doc.state -is [PSCustomObject])
    } catch { return $false }
}

function Get-LocalFiles {
    if ([IO.Directory]::Exists($saves)) {
        Get-ChildItem -LiteralPath $saves -File -Force | Where-Object {
            -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint)
        }
    }
}

function New-BackupPath($folder, $prefix) {
    if (-not $folder) { throw '找不到备份目录' }
    $base = Join-Path $folder "$prefix-$(Get-Date -Format yyyyMMdd-HHmmss)"
    $path = "$base.zip"
    for ($i = 1; [IO.File]::Exists($path); $i++) { $path = "$base-$i.zip" }
    return $path
}

function Write-Backup($files, $target, [switch]$Snapshot) {
    $slots = @(foreach ($file in $files) {
        if ($file.Name -match "^$slotPattern\.json\z" -and (Test-Save $file.FullName)) {
            $file.BaseName
        }
    })
    if (-not $Snapshot -and !$slots.Count) {
        Write-Host '没有找到有效存档。请先在游戏中存档，再进行备份。'
        return
    }

    $folder = [IO.Path]::GetDirectoryName($target)
    if ([IO.File]::Exists($target)) { throw "备份文件已存在，请更换文件名。$target" }
    [void][IO.Directory]::CreateDirectory($folder)
    $tmp = Join-Path $folder ([IO.Path]::GetRandomFileName())
    try {
        $zip = [IO.Compression.ZipFile]::Open($tmp, 'Create', $utf8)
        try {
            $count = 0
            foreach ($file in $files) {
                if ($file.Name -eq 'nk2_save_backup.json') { continue }
                [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $file.FullName, $file.Name)
                $count++
            }
            $manifest = [ordered]@{
                exported_at = [DateTimeOffset]::Now.ToString('o')
                slots = $slots
                file_count = $count
            }
            $writer = [IO.StreamWriter]::new($zip.CreateEntry('nk2_save_backup.json').Open(), $utf8)
            try { $writer.Write(($manifest | ConvertTo-Json)) } finally { $writer.Dispose() }
        } finally { $zip.Dispose() }
        [IO.File]::Move($tmp, $target)
    } finally { [IO.File]::Delete($tmp) }

    if ($Snapshot) { Write-Host "还原前自动备份已保存到 $target" }
    else {
        Write-Host "已备份 $($slots.Count) 个槽位，保存到 $target"
        if ($interactive) {
            try { Start-Process explorer.exe -ArgumentList ('/select,"' + $target + '"') }
            catch { Write-Host '请按上方路径查看备份文件。' }
        }
    }
}

function Backup-Saves {
    # 手动备份不带入误放在存档目录中的其他文档。还原前快照保留全部普通文件。
    $files = @(Get-LocalFiles | Where-Object {
        $_.Name -match '^(slot_.*|auto_.*|auto|suspend)\.json\z|\.(bak|png|webp|jpg|jpeg)\z'
    })
    if ($zipPath) { Write-Backup $files $zipPath; return }
    $prefix = '大航海2RE-存档备份'
    try {
        Write-Backup $files (New-BackupPath ([Environment]::GetFolderPath('DesktopDirectory')) $prefix)
    } catch {
        $fallback = Join-Path (Split-Path -LiteralPath $env:NK2_TOOL) 'save-backups'
        Write-Backup $files (New-BackupPath $fallback $prefix)
    }
}

function Read-Backup($folder) {
    # 只暂存已知槽位文件，所有条目（含忽略的文件）都先过路径检查。
    $seen = @{}
    $total = 0
    $zip = [IO.Compression.ZipFile]::OpenRead($zipPath)
    try {
        foreach ($entry in $zip.Entries) {
            $name = $entry.FullName.Replace('\', '/')
            if ($name.Contains('..') -or $name -match '^/|:|[\x00-\x1f]') { throw $invalid }
            $name = $name -replace '^saves/', ''
            if ($name -notmatch "^$slotPattern\.(json|bak|json\.bak|png|webp|jpg|jpeg)\z") { continue }
            $name = $name.ToLowerInvariant()
            $total += $entry.Length
            if ($seen.ContainsKey($name) -or $entry.Length -gt 32MB -or $total -gt 256MB) {
                throw $invalid
            }
            $seen[$name] = $true
            $source = $entry.Open()
            try {
                $dest = [IO.File]::Create((Join-Path $folder $name))
                try {
                    $buffer = [byte[]]::new(65536)
                    while (($n = $source.Read($buffer, 0, $buffer.Length)) -gt 0) {
                        if ($dest.Length + $n -gt $entry.Length) { throw $invalid }
                        $dest.Write($buffer, 0, $n)
                    }
                    if ($dest.Length -ne $entry.Length) { throw $invalid }
                } finally { $dest.Dispose() }
            } finally { $source.Dispose() }
        }
    } finally { $zip.Dispose() }

    foreach ($file in Get-ChildItem -LiteralPath $folder -Filter '*.json' -File) {
        if (Test-Save $file.FullName) { $file.BaseName }
        else { Write-Host "已跳过无法读取的 $($file.Name)" }
    }
}

function Assert-GameClosed {
    if ([Diagnostics.Process]::GetProcessesByName('NewKoukai2').Length) {
        throw '请先关闭《大航海时代Ⅱ RE》后再还原存档'
    }
}

function Install-File($source, $target) {
    # 同卷临时文件写完后再替换。合并时即使目标刚被其他程序创建也不覆盖。
    $tmp = Join-Path $saves ([IO.Path]::GetRandomFileName())
    try {
        [IO.File]::Copy($source, $tmp)
        if ($mode -eq 'overwrite' -and [IO.File]::Exists($target)) {
            [IO.File]::Replace($tmp, $target, "$tmp.old")
            [IO.File]::Delete("$tmp.old")
        } else { [IO.File]::Move($tmp, $target) }
    } finally { [IO.File]::Delete($tmp) }
}

function Restore-Saves {
    Assert-GameClosed
    $stage = Join-Path ([IO.Path]::GetTempPath()) ([IO.Path]::GetRandomFileName())
    [void][IO.Directory]::CreateDirectory($stage)
    try {
        try { $slots = @(Read-Backup $stage) } catch { throw $invalid }
        if (!$slots.Count) { throw $invalid }
        if ($interactive) {
            Write-Host "备份包 $zipPath"
            Write-Host "找到 $($slots.Count) 个槽位。还原前会自动备份现有文件。"
            Write-Host '1 安全合并（推荐，只补缺失槽位）    2 完整覆盖（替换包内对应槽位）'
            $choice = Read-Host '按回车安全合并，输入 2 覆盖，输入 0 取消'
            if ($choice -eq '2') { $mode = 'overwrite' }
            elseif ($choice -notin '', '1') { return }
        }
        Assert-GameClosed
        $files = @(Get-LocalFiles)
        if ($files.Count) {
            $folder = Join-Path (Split-Path -LiteralPath $saves) 'save-backups'
            Write-Backup $files (New-BackupPath $folder '还原前自动备份') -Snapshot
        }
        Assert-GameClosed
        [void][IO.Directory]::CreateDirectory($saves)
        $count = 0
        foreach ($slot in $slots) {
            $base = Join-Path $saves $slot
            if ($mode -eq 'merge' -and [IO.File]::Exists("$base.json")) { continue }
            Assert-GameClosed
            Install-File (Join-Path $stage "$slot.json") "$base.json"
            foreach ($ext in 'bak', 'json.bak', 'png', 'webp', 'jpg', 'jpeg') {
                $source = Join-Path $stage "$slot.$ext"
                $target = "$base.$ext"
                if ($mode -eq 'merge' -and [IO.File]::Exists($target)) { continue }
                if ([IO.File]::Exists($source)) { Install-File $source $target }
                elseif ($mode -eq 'overwrite' -and $ext.EndsWith('bak')) { [IO.File]::Delete($target) }
            }
            $count++
        }
        Write-Host "已还原 $count 个槽位，保留 $($slots.Count - $count) 个已有槽位。"
    } finally { [IO.Directory]::Delete($stage, $true) }
}

function Show-Menu {
    Write-Host '《大航海时代Ⅱ RE》存档备份与还原'
    Write-Host 'Windows 同机解压新版会自动保留老存档。换电脑或重装系统前，用本工具一键备份即可。'
    Write-Host '请将备份另存到移动硬盘或云盘。也可以直接把备份 zip 拖到本工具图标上还原。'
    Write-Host '1 备份全部存档到桌面    2 选择备份还原    3 打开存档文件夹    0 退出'
    switch (Read-Host '请选择') {
        '1' { Backup-Saves }
        '2' {
            Add-Type -AssemblyName System.Windows.Forms
            $dialog = [Windows.Forms.OpenFileDialog]::new()
            $dialog.Filter = '存档备份 (*.zip)|*.zip'
            try {
                if ($dialog.ShowDialog() -ne 'OK') { return }
                $zipPath = $dialog.FileName
            } finally { $dialog.Dispose() }
            Restore-Saves
        }
        '3' {
            [void][IO.Directory]::CreateDirectory($saves)
            Start-Process explorer.exe -ArgumentList ('"' + $saves + '"')
        }
        default { exit 0 }
    }
}

try {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $params = @($env:NK2_1, $env:NK2_2, $env:NK2_3, $env:NK2_4, $env:NK2_5, $env:NK2_6, $env:NK2_7)
    $interactive = !($params -match '^--(backup|restore)$')
    $seenOptions = @{}
    for ($i = 0; $i -lt $params.Count; $i++) {
        $key = $params[$i]
        if (!$key) { continue }
        if ($key -like '*.zip' -and !$action -and $interactive) {
            $action = 'restore'
            $zipPath = [IO.Path]::GetFullPath($key)
            continue
        }
        $value = $params[++$i]
        if (!$value -or $seenOptions.ContainsKey($key)) { throw '参数缺失或重复' }
        $seenOptions[$key] = $true
        switch ($key) {
            '--saves-dir' { $saves = [IO.Path]::GetFullPath($value).TrimEnd('\') }
            '--mode' { $mode = $value }
            { $_ -in '--backup', '--restore' } {
                if ($action -or $value -notlike '*.zip') { throw '请指定一个 zip 文件' }
                $action = $key.Substring(2)
                $zipPath = [IO.Path]::GetFullPath($value)
            }
            default { throw "未知参数 $key" }
        }
    }
    if ($seenOptions['--mode'] -and ($action -ne 'restore' -or $mode -notin 'merge', 'overwrite')) {
        throw '还原模式应为 merge 或 overwrite'
    }
    switch ($action) {
        'backup' { Backup-Saves }
        'restore' { Restore-Saves }
        default { Show-Menu }
    }
    if ($interactive) { [void](Read-Host '按回车退出') }
    exit 0
} catch {
    Write-Host "操作未完成。$($_.Exception.Message)"
    if ($interactive) { [void](Read-Host '按回车退出') }
    exit 1
}
