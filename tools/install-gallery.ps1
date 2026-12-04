# Install or reopen the BioFigure local gallery on Windows.
& {
    function Find-BioFigureGit {
        $git = Get-Command git.exe -CommandType Application -ErrorAction SilentlyContinue
        if ($git) { return $git.Path }

        foreach ($key in 'HKCU:\SOFTWARE\GitForWindows', 'HKLM:\SOFTWARE\GitForWindows', 'HKLM:\SOFTWARE\WOW6432Node\GitForWindows') {
            $installPath = Get-ItemPropertyValue -LiteralPath $key -Name InstallPath -ErrorAction SilentlyContinue
            if ($installPath) {
                $exe = Join-Path $installPath 'cmd\git.exe'
                if (Test-Path -LiteralPath $exe -PathType Leaf) { return $exe }
            }
        }
    }

    $gitExe = Find-BioFigureGit
    if (-not $gitExe) {
        if (-not (Get-Command winget.exe -CommandType Application -ErrorAction SilentlyContinue)) {
            throw 'WinGet is required to install Git. Install Microsoft App Installer or Git for Windows, then rerun.'
        }
        winget.exe install --id Git.Git -e --source winget --silent --accept-source-agreements --accept-package-agreements
        $installExit = $LASTEXITCODE
        $gitExe = Find-BioFigureGit
        if (-not $gitExe) { throw "Git is unavailable after WinGet (exit $installExit). Check the installer output above." }
    }

    $repo = 'https://github.com/Woyekun-cell/BioFigure.git'
    $dir = Join-Path ([Environment]::GetFolderPath('DesktopDirectory')) 'BioFigure'
    $launcher = Join-Path $dir 'Open BioFigure.cmd'
    if (-not (Test-Path -LiteralPath (Join-Path $dir '.git'))) {
        & $gitExe clone --depth 1 --filter=blob:none --sparse $repo $dir
        if ($LASTEXITCODE -ne 0) { throw 'BioFigure download failed. See the Git message above.' }
    }
    if (-not (Test-Path -LiteralPath (Join-Path $dir 'biofigure\bin\biofigure') -PathType Leaf)) {
        $origin = & $gitExe -C $dir remote get-url origin
        if ($LASTEXITCODE -ne 0 -or $origin -ne $repo) { throw "Check the existing folder at $dir before continuing." }
        & $gitExe -C $dir sparse-checkout set biofigure
        if ($LASTEXITCODE -ne 0) { throw 'BioFigure checkout failed. See the Git message above.' }
    }
    if (-not (Test-Path -LiteralPath $launcher -PathType Leaf)) { throw "Missing launcher at $launcher." }
    & $launcher
    if ($LASTEXITCODE -ne 0) { throw "BioFigure launcher exited with code $LASTEXITCODE." }
}
