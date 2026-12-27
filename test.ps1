# Checks apply and undo from every starting value. By default on a throwaway key in HKCU, never the real setting.
# -Root 'HKLM:\SOFTWARE' runs the same checks on the REAL setting: only for a disposable computer (GitHub Actions does it).
param([string]$Root = 'HKCU:\Software\QuietAdminTest')
$ErrorActionPreference = 'Stop'
$tool = Join-Path $PSScriptRoot 'quiet-admin.ps1'
$policy = "$Root\Microsoft\Windows\CurrentVersion\Policies\System"
$name = 'ConsentPromptBehaviorAdmin'
$fails = 0
function Run($a) { $script:said = & $tool $a -Root $Root; $script:code = $LASTEXITCODE }
function Snapshot { $p = Get-ItemProperty $policy; ($p.PSObject.Properties | Where-Object Name -notlike 'PS*' | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ';' }
function Start-At($v, $desktop) {
    if ($null -eq $v) { Remove-ItemProperty $policy $name -ErrorAction SilentlyContinue } else { Set-ItemProperty $policy $name $v -Type DWord }
    Set-ItemProperty $policy PromptOnSecureDesktop $desktop -Type DWord
}
function Check($what, $ok) { if (-not $ok) { $script:fails++; Write-Output "FAIL $what (said: $said)" } }

if ($Root -like 'HKCU:*') { $null = New-Item $policy -Force }
Set-ItemProperty $policy EnableLUA 1 -Type DWord
try {
    foreach ($d in 0, 1) { foreach ($c in $null, 0, 1, 2, 3, 4, 5) {
        $at = "from c='$c' d=$d"
        Start-At $c $d; $s = Snapshot
        Start-At 0 $d; $want = Snapshot; Start-At $c $d
        Run undo;  Check "undo before apply refuses, $at" ($code -eq 2 -and (Snapshot) -eq $s)
        Run apply; Check "1 only c changes, to 0, $at" ($code -eq 0 -and (Snapshot) -eq $want)
        Run apply; Check "2 twice is the same, $at" ($code -eq 0 -and (Snapshot) -eq $want)
        Run undo;  Check "3 exact old state, $at" ($code -eq 0 -and (Snapshot) -eq $s)
        Check "nothing left behind, $at" (-not (Test-Path "$Root\QuietAdmin"))
    } }
    Start-At 5 1; Run apply; Start-At 2 1; Run apply; Run undo
    Check 'a value changed by hand in between is the one restored' ((Get-ItemProperty $policy).$name -eq 2)
    Start-At 5 1; Run apply; Set-ItemProperty "$Root\QuietAdmin" Before '99'; $s = Snapshot; Run undo
    Check 'a damaged saved value is refused' ($code -eq 2 -and (Snapshot) -eq $s)
    Remove-Item "$Root\QuietAdmin"
    Start-At 5 1; Run verify; Check 'verify says 1 when the setting is not 0' ($code -eq 1)
    Set-ItemProperty $policy EnableLUA 0 -Type DWord; $s = Snapshot; Run apply
    Check 'apply refuses when UAC is off' ($code -eq 2 -and (Snapshot) -eq $s)
} finally { if ($Root -like 'HKCU:*') { Remove-Item $Root -Recurse } }
if ($fails) { Write-Output "$fails failed"; exit 1 }
Write-Output "All passed on $Root"; exit 0
