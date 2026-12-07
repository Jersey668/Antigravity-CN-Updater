<#
.SYNOPSIS
    Google Antigravity 一键自动更新并重新汉化脚本。
.DESCRIPTION
    自动查询 GitHub 仓库 yiheng8023/antigravity-chinese 的最新发行版：
    - 若本地尚未下载最新版本，则自动下载、解压并安装依赖；
    - 若本地已是最新版本或网络不可用，则直接复用本地最新版本目录；
    - 安全检测并征得用户同意后关闭正在运行的 Antigravity 客户端；
    - 调用最新汉化工具执行客户端汉化与社区插件更新，并在完成后可选重新启动客户端。
.PARAMETER CheckOnly
    仅执行环境检查、最新版本查询与本地状态检测，不关闭客户端且不修改任何客户端文件。
.PARAMETER NoLaunch
    汉化完成后不询问或启动 Antigravity 客户端。
.PARAMETER NoPause
    供外层批处理识别以跳过结束暂停，脚本内部忽略此参数。
#>
param(
    [switch]$CheckOnly,
    [switch]$NoLaunch,
    [switch]$NoPause
)

$ErrorActionPreference = 'Stop'

# 强制统一控制台编码与 TLS 1.2，兼容 Windows PowerShell 5.1
try {
    [Console]::InputEncoding = New-Object System.Text.UTF8Encoding($false)
    [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
    $OutputEncoding = New-Object System.Text.UTF8Encoding($false)
} catch {}
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$BaseDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoOwner = 'yiheng8023'
$RepoName = 'antigravity-chinese'
$LatestApiUrl = "https://api.github.com/repos/$RepoOwner/$RepoName/releases/latest"

function Write-Section {
    param([string]$Text)
    Write-Host ""
    Write-Host "============================================================" -ForegroundColor DarkCyan
    Write-Host " $Text" -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor DarkCyan
}

function Convert-ToSemVer {
    <#
    .SYNOPSIS
        将形如 v3.3.67 或 3.3.67 的版本字符串解析为可比较的 [version] 对象。
    #>
    param([string]$VersionText)
    if ([string]::IsNullOrWhiteSpace($VersionText)) { return $null }
    $clean = $VersionText.Trim() -replace '^[vV]', ''
    if ($clean -match '^(\d+\.\d+\.\d+(?:\.\d+)?)') {
        try {
            return [version]$Matches[1]
        } catch {
            return $null
        }
    }
    return $null
}

function Find-AntigravityExe {
    <#
    .SYNOPSIS
        查找本机安装的 Antigravity.exe 路径。
    #>
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA 'Programs\antigravity\Antigravity.exe'),
        (Join-Path $env:ProgramFiles 'antigravity\Antigravity.exe'),
        (Join-Path $env:ProgramFiles 'Google Antigravity\Antigravity.exe'),
        (Join-Path $env:APPDATA 'antigravity\Antigravity.exe')
    )
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path -LiteralPath $candidate)) {
            return $candidate
        }
    }
    return $null
}

function Get-LocalLatestToolkit {
    <#
    .SYNOPSIS
        扫描基础目录下版本号最高的 antigravity-chinese-* 本地目录。
    #>
    param([string]$RootDir)
    $dirs = Get-ChildItem -LiteralPath $RootDir -Directory -ErrorAction SilentlyContinue

    $best = $null
    foreach ($dir in $dirs) {
        if ($dir.Name -notmatch '^antigravity-chinese-(.+)$') { continue }
        $verText = $Matches[1]
        if (-not (Test-Path -LiteralPath (Join-Path $dir.FullName 'cli.js'))) { continue }

        $ver = Convert-ToSemVer $verText
        if ($null -eq $ver) { continue }
        if ($null -eq $best -or $ver -gt $best.Version) {
            $best = [PSCustomObject]@{
                Version     = $ver
                VersionText = $verText
                Path        = $dir.FullName
            }
        }
    }
    return $best
}

function Get-RunningAntigravityProcesses {
    return @(Get-Process -Name 'Antigravity' -ErrorAction SilentlyContinue)
}

function Test-AsarWritable {
    <#
    .SYNOPSIS
        检测 app.asar 当前是否已解除文件占用锁。
    #>
    param([string]$AsarPath)
    if (-not $AsarPath -or -not (Test-Path -LiteralPath $AsarPath)) {
        return $true
    }
    try {
        $stream = [System.IO.File]::Open($AsarPath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
        $stream.Close()
        return $true
    } catch {
        return $false
    }
}

Write-Section "Google Antigravity 一键更新并汉化工具"

# ------------------------------------------------------------------
# [1/5] 环境与客户端预检
# ------------------------------------------------------------------
Write-Host "[1/5] 正在检查运行环境与本机客户端..." -ForegroundColor Yellow

$nodeCmd = Get-Command node -ErrorAction SilentlyContinue
if (-not $nodeCmd) {
    Write-Host "[错误] 未检测到 Node.js，请先安装 Node.js (>= 18) 后重试。" -ForegroundColor Red
    exit 1
}
$nodeVersion = (& node -v 2>$null).Trim()
Write-Host "  - Node.js 版本:   $nodeVersion"

$exePath = Find-AntigravityExe
$asarPath = $null
if ($exePath) {
    $verInfo = (Get-Item -LiteralPath $exePath).VersionInfo
    $appVersion = if ($verInfo.FileVersion) { $verInfo.FileVersion } else { $verInfo.ProductVersion }
    $asarPath = Join-Path (Split-Path -Parent $exePath) 'resources\app.asar'
    Write-Host "  - 客户端路径:     $exePath"
    Write-Host "  - 客户端版本:     $appVersion"
} else {
    Write-Host "  - 客户端路径:     未检测到默认安装的 Antigravity.exe（将继续尝试自动探测）" -ForegroundColor DarkYellow
}

# ------------------------------------------------------------------
# [2/5] 检查最新汉化发行版
# ------------------------------------------------------------------
Write-Host ""
Write-Host "[2/5] 正在检查最新汉化工具版本..." -ForegroundColor Yellow

$localLatest = Get-LocalLatestToolkit -RootDir $BaseDir
if ($localLatest) {
    Write-Host "  - 本地最新版本:   v$($localLatest.VersionText) ($($localLatest.Path))"
} else {
    Write-Host "  - 本地最新版本:   未检测到本地汉化目录"
}

$remoteTag = $null
$remoteVersionText = $null
$remoteVersion = $null
$remoteReleaseName = $null
$remoteZipUrl = $null

try {
    $release = Invoke-RestMethod -Uri $LatestApiUrl -Headers @{ 'User-Agent' = 'Antigravity-Chinese-Updater' } -TimeoutSec 15
    $remoteTag = [string]$release.tag_name
    $remoteVersionText = $remoteTag.Trim() -replace '^[vV]', ''
    $remoteVersion = Convert-ToSemVer $remoteVersionText
    $remoteReleaseName = [string]$release.name
    $remoteZipUrl = "https://github.com/$RepoOwner/$RepoName/archive/refs/tags/$remoteTag.zip"
    Write-Host "  - 云端最新版本:   $remoteTag ($remoteReleaseName)" -ForegroundColor Green
} catch {
    Write-Host "  - [提示] 查询 GitHub 最新版本失败，将自动回退使用本地最新汉化工具。" -ForegroundColor DarkYellow
    Write-Host "    原因: $($_.Exception.Message)" -ForegroundColor DarkGray
}

# ------------------------------------------------------------------
# [3/5] 准备目标汉化工具目录与依赖
# ------------------------------------------------------------------
Write-Host ""
Write-Host "[3/5] 正在准备汉化工具目录与本地依赖..." -ForegroundColor Yellow

$targetToolkitDir = $null
$needDownload = $false

if ($remoteVersion -and $remoteZipUrl) {
    $expectedDir = Join-Path $BaseDir "antigravity-chinese-$remoteVersionText"
    if (Test-Path -LiteralPath (Join-Path $expectedDir 'cli.js')) {
        $targetToolkitDir = $expectedDir
        Write-Host "  - 已存在最新汉化版本目录，直接复用: $targetToolkitDir" -ForegroundColor Green
    } elseif ($localLatest -and $localLatest.Version -ge $remoteVersion) {
        $targetToolkitDir = $localLatest.Path
        Write-Host "  - 本地版本已不低于云端版本，直接复用: $targetToolkitDir" -ForegroundColor Green
    } else {
        $needDownload = $true
        $targetToolkitDir = $expectedDir
    }
} elseif ($localLatest) {
    $targetToolkitDir = $localLatest.Path
    Write-Host "  - 使用本地最新目录: $targetToolkitDir" -ForegroundColor Green
} else {
    Write-Host "[错误] 无法连接 GitHub 且本地不存在任何 antigravity-chinese 目录，无法继续。" -ForegroundColor Red
    exit 1
}

if ($needDownload) {
    if ($CheckOnly) {
        Write-Host "  - [预检模式] 发现新版本 $remoteTag，正式运行时将自动下载至: $targetToolkitDir" -ForegroundColor Cyan
        if ($localLatest) {
            $targetToolkitDir = $localLatest.Path
        }
    } else {
        $tempZip = Join-Path $BaseDir "antigravity-chinese-$remoteVersionText.zip"
        $tempExtractDir = Join-Path $BaseDir "__extract_temp_$remoteVersionText"
        try {
            Write-Host "  - 正在下载 $remoteTag ..."
            if (Test-Path -LiteralPath $tempZip) { Remove-Item -LiteralPath $tempZip -Force }
            if (Test-Path -LiteralPath $tempExtractDir) { Remove-Item -LiteralPath $tempExtractDir -Recurse -Force }

            Invoke-WebRequest -Uri $remoteZipUrl -OutFile $tempZip -UseBasicParsing -TimeoutSec 60
            Write-Host "  - 正在解压至临时目录..."
            Expand-Archive -LiteralPath $tempZip -DestinationPath $tempExtractDir -Force

            # 自动定位包含 cli.js 的解压目录，防止压缩包顶层目录命名差异
            $extractedRoot = Get-ChildItem -LiteralPath $tempExtractDir -Directory |
                Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'cli.js') } |
                Select-Object -First 1

            if (-not $extractedRoot) {
                throw "解压后的压缩包中未找到 cli.js"
            }

            if (Test-Path -LiteralPath $targetToolkitDir) {
                Remove-Item -LiteralPath $targetToolkitDir -Recurse -Force
            }
            Move-Item -LiteralPath $extractedRoot.FullName -Destination $targetToolkitDir
            Write-Host "  - 已成功部署最新版汉化工具: $targetToolkitDir" -ForegroundColor Green
        } catch {
            Write-Host "  - [警告] 下载或解压新版本失败: $($_.Exception.Message)" -ForegroundColor DarkYellow
            if ($localLatest) {
                Write-Host "  - 将自动降级复用本地版本: $($localLatest.Path)" -ForegroundColor DarkYellow
                $targetToolkitDir = $localLatest.Path
            } else {
                Write-Host "[错误] 下载失败且无可用的本地回退版本。" -ForegroundColor Red
                exit 1
            }
        } finally {
            if (Test-Path -LiteralPath $tempZip) { Remove-Item -LiteralPath $tempZip -Force -ErrorAction SilentlyContinue }
            if (Test-Path -LiteralPath $tempExtractDir) { Remove-Item -LiteralPath $tempExtractDir -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }
}

# 检查并按需安装本地 node_modules 依赖（优先使用 npm.cmd 规避 PowerShell 执行策略限制）
$asarBinPath = Join-Path $targetToolkitDir 'node_modules\.bin\asar.cmd'
if (-not (Test-Path -LiteralPath $asarBinPath)) {
    if ($CheckOnly) {
        Write-Host "  - [预检模式] 目标目录尚未安装本地依赖，正式运行时将自动执行 npm install。" -ForegroundColor Cyan
    } else {
        Write-Host "  - 首次使用该版本目录，正在安装本地依赖 (npm.cmd install)..."
        Push-Location -LiteralPath $targetToolkitDir
        try {
            & npm.cmd install --no-audit --no-fund
            if ($LASTEXITCODE -ne 0) {
                Write-Host "  - [提示] npm install 返回非零退出码 ($LASTEXITCODE)，将尝试由 cli.js 回退调用 npx。" -ForegroundColor DarkYellow
            } else {
                Write-Host "  - 本地依赖安装完成。" -ForegroundColor Green
            }
        } finally {
            Pop-Location
        }
    }
} else {
    Write-Host "  - 本地依赖已就绪 (asar.cmd 可用)。" -ForegroundColor Green
}

# 预检模式：输出当前状态并安全结束
if ($CheckOnly) {
    Write-Host ""
    Write-Host "[预检模式] 正在调用 cli.js status 检查当前状态..." -ForegroundColor Cyan
    Push-Location -LiteralPath $targetToolkitDir
    try {
        & node cli.js status
    } finally {
        Pop-Location
    }
    Write-Host ""
    Write-Host "[预检完成] 未关闭客户端，未修改任何文件。" -ForegroundColor Green
    exit 0
}

# ------------------------------------------------------------------
# [4/5] 安全检查客户端进程，避免文件锁冲突
# ------------------------------------------------------------------
Write-Host ""
Write-Host "[4/5] 正在检查 Antigravity 运行状态..." -ForegroundColor Yellow

$runningProcs = Get-RunningAntigravityProcesses
if ($runningProcs.Count -gt 0) {
    if ($env:ANTIGRAVITY_AGENT -or $env:ANTIGRAVITY_CONVERSATION_ID -or $env:ANTIGRAVITY_AGENTAPI_EXE) {
        Write-Host "  - [安全拦截] 检测到当前在 Antigravity 智能体会话内部运行，禁止强杀自身宿主进程。" -ForegroundColor Red
        Write-Host "  - 请退出 Antigravity 后，在文件资源管理器中直接双击 一键汉化Antigravity.bat 运行。" -ForegroundColor Cyan
        exit 1
    }

    Write-Host "  - 检测到 Antigravity 客户端当前正在运行（共 $($runningProcs.Count) 个进程）。" -ForegroundColor DarkYellow
    Write-Host "  - 写入汉化补丁前必须关闭客户端以释放 app.asar 文件锁。" -ForegroundColor DarkYellow
    $answer = Read-Host "  👉 是否由本脚本自动关闭 Antigravity 并继续？输入 [y] 关闭，输入其他键取消"
    if ($answer -notmatch '^(?i)y(es)?$') {
        Write-Host ""
        Write-Host "已取消操作。请先保存工作并手动退出 Antigravity，再重新双击本脚本。" -ForegroundColor Cyan
        exit 0
    }

    Write-Host "  - 正在关闭 Antigravity 进程..."
    # 先尝试温和关闭主窗口，再清理残留子进程
    foreach ($p in $runningProcs) {
        try { $null = $p.CloseMainWindow() } catch {}
    }
    Start-Sleep -Seconds 2

    if ((Get-RunningAntigravityProcesses).Count -gt 0) {
        & taskkill.exe /F /IM Antigravity.exe 2>$null | Out-Null
    }

    # 等待进程退出与文件锁完全释放（最多 10 秒）
    $unlocked = $false
    for ($i = 0; $i -lt 20; $i++) {
        $stillRunning = (Get-RunningAntigravityProcesses).Count -gt 0
        if (-not $stillRunning -and (Test-AsarWritable -AsarPath $asarPath)) {
            $unlocked = $true
            break
        }
        Start-Sleep -Milliseconds 500
    }

    if (-not $unlocked) {
        Write-Host "[错误] Antigravity 进程未能完全退出或 app.asar 仍被占用，请手动退出后重试。" -ForegroundColor Red
        exit 1
    }
    Write-Host "  - 客户端已安全退出，资源锁已释放。" -ForegroundColor Green
} else {
    Write-Host "  - 客户端未运行，可直接写入补丁。" -ForegroundColor Green
}

# ------------------------------------------------------------------
# [5/5] 执行汉化与社区插件同步
# ------------------------------------------------------------------
Write-Host ""
Write-Host "[5/5] 正在执行汉化补丁安装与社区插件更新..." -ForegroundColor Yellow

$installExitCode = 0
Push-Location -LiteralPath $targetToolkitDir
try {
    & node cli.js install --with-plugin
    $installExitCode = $LASTEXITCODE
} finally {
    Pop-Location
}

if ($installExitCode -ne 0) {
    Write-Host ""
    Write-Host "[失败] 汉化安装过程返回错误码: $installExitCode，请查看上方日志。" -ForegroundColor Red
    exit $installExitCode
}

Write-Section "汉化已完成！"

if (-not $NoLaunch -and $exePath -and (Test-Path -LiteralPath $exePath)) {
    $launchAnswer = Read-Host "👉 是否立即启动 Google Antigravity？[Y/n] (直接按回车默认启动)"
    if ([string]::IsNullOrWhiteSpace($launchAnswer) -or $launchAnswer -match '^(?i)y(es)?$') {
        Write-Host "正在启动 Google Antigravity..." -ForegroundColor Green
        Start-Process -FilePath $exePath
    }
}

exit 0
