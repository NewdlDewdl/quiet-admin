<#
.SYNOPSIS
  Stop Windows asking administrators "Do you want to allow this app to make changes?", and put it back exactly.
.EXAMPLE
  .\quiet-admin.ps1 apply     # elevated: administrator requests are granted without the prompt
  .\quiet-admin.ps1 verify    # not elevated: real launches, 0 = no prompt, 1 = prompts, 2 = cannot tell
  .\quiet-admin.ps1 undo      # elevated: your exact old setting
#>
param(
    [ValidateSet('status', 'apply', 'verify', 'undo')] [string]$Action = 'status',
    [string]$Root = 'HKLM:\SOFTWARE'   # the tests point this at a throwaway key
)
$ErrorActionPreference = 'Stop'
$policy = "$Root\Microsoft\Windows\CurrentVersion\Policies\System"
$saved  = "$Root\QuietAdmin"           # under HKLM, so only an administrator can change what undo restores
$name   = 'ConsentPromptBehaviorAdmin'

function Read-Value($key, $value) { (Get-ItemProperty -LiteralPath $key -ErrorAction SilentlyContinue).$value }
function Show($v) { if ($null -eq $v) { 'not set' } else { "$v" } }
function Stop-With($code, $text) { Write-Output $text; exit $code }

function Set-Prompt($v) {
    if ($null -eq $v) { Remove-ItemProperty -LiteralPath $policy -Name $name -ErrorAction SilentlyContinue }
    else { Set-ItemProperty -LiteralPath $policy -Name $name -Value ([int]$v) -Type DWord }
    $now = Read-Value $policy $name
    if ($now -ne $v) { Stop-With 2 "FAILED: wrote $(Show $v), read back $(Show $now)." }
}

# Milliseconds until a program has started, and whether it really ran as administrator.
function Measure-Launch([switch]$AsAdmin) {
    $check = 'exit [int]([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(544)'
    $how = @{ FilePath = 'powershell.exe'; ArgumentList = "-NoProfile -Command $check"; WindowStyle = 'Hidden'; PassThru = $true }
    if ($AsAdmin) { $how.Verb = 'RunAs' }
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $p = Start-Process @how            # with RunAs this returns only after the prompt, if there is one
    $ms = $clock.ElapsedMilliseconds
    $null = $p.Handle; $p.WaitForExit()
    [pscustomobject]@{ Ms = $ms; Admin = $p.ExitCode -eq 1 }
}

$elevated = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(544)
$now = Read-Value $policy $name
$uacOn = (Read-Value $policy 'EnableLUA') -eq 1

if ($Action -eq 'status') {
    $undoTo = Read-Value $saved 'Before'
    "Prompt setting ($name): $(Show $now)   [0 = no prompt, 5 = Windows default]"
    "User Account Control: $(if ($uacOn) { 'on' } else { 'off' })"
    "undo would restore: $(if ($null -eq $undoTo) { 'nothing saved' } else { $undoTo })"
    exit 0
}

if ($Action -eq 'verify') {
    if (-not $uacOn) { Stop-With 2 'CANNOT TELL: User Account Control is off.' }
    if ($now -ne 0) { Stop-With 1 "PROMPTS: the setting is $(Show $now), not 0." }
    if ($elevated) { Stop-With 2 'CANNOT TELL: this window is already administrator, and it never prompts. Use a normal one.' }
    try {
        $null = Measure-Launch         # warm up, so neither side pays for a cold start
        $pairs = 1..3 | ForEach-Object { [pscustomobject]@{ Normal = Measure-Launch; Admin = Measure-Launch -AsAdmin } }
    } catch { Stop-With 1 "PROMPTS: a trial launch was refused ($($_.Exception.Message))" }
    $normal = ($pairs.Normal.Ms | Measure-Object -Maximum).Maximum
    $admin  = ($pairs.Admin.Ms  | Measure-Object -Maximum).Maximum
    "Normal launches: $($pairs.Normal.Ms -join ', ') ms. Administrator launches: $($pairs.Admin.Ms -join ', ') ms."
    if ($pairs.Admin.Admin -contains $false) { Stop-With 2 'CANNOT TELL: a trial did not get administrator rights.' }
    # Nobody can see a prompt appear, read it and answer it in under half a second.
    if ($admin -le $normal + 500) { Stop-With 0 'NO PROMPT: every administrator launch started within half a second of a normal one.' }
    Stop-With 2 'CANNOT TELL: an administrator launch was slower. If you saw no prompt, the computer is busy: run it again.'
}

if ($Root -like 'HKLM:*' -and -not $elevated) { Stop-With 2 'Open PowerShell with "Run as administrator" and run this again. Nothing was changed.' }

if ($Action -eq 'apply') {
    if (-not $uacOn) { Stop-With 2 'User Account Control is off, so there is no prompt to remove. Nothing was changed.' }
    # Already 0 with something saved means apply ran before: keep that older value.
    if ($now -ne 0 -or $null -eq $now -or $null -eq (Read-Value $saved 'Before')) {
        $null = New-Item -Path $saved -Force
        Set-ItemProperty -LiteralPath $saved -Name 'Before' -Value (Show $now) -Type String
    }
    Set-Prompt 0
    Stop-With 0 "Done, no restart needed. Was: $(Show $now). Now check it from a normal window: .\quiet-admin.ps1 verify"
}

$before = Read-Value $saved 'Before'
if ($null -eq $before) { Stop-With 2 'Nothing saved to restore. Nothing was changed.' }
if ($before -notmatch '^([0-5]|not set)$') { Stop-With 2 "The saved value '$before' is not valid. Nothing was changed." }
Set-Prompt $(if ($before -eq 'not set') { $null } else { [int]$before })
Remove-Item -LiteralPath $saved
Stop-With 0 "Restored: $before."
