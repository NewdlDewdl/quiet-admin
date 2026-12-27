# quiet-admin

Windows covers the screen and asks "Do you want to allow this app to make changes to your device?" each time a program wants administrator rights. This stops the question for administrator accounts, proves it stopped, and can put your exact old setting back.

**The cost:** any program you run can then take administrator rights without asking you, malware included. Only use it on a computer where you accept that.

## Use

[Download it](https://github.com/NewdlDewdl/quiet-admin/archive/refs/heads/main.zip) and unzip it, or `git clone https://github.com/NewdlDewdl/quiet-admin`. It is one PowerShell file with nothing to install, for the PowerShell that comes with Windows.

Open PowerShell with "Run as administrator", go to that folder with `cd`, and run:

```powershell
powershell -ExecutionPolicy Bypass -File .\quiet-admin.ps1 apply
```

Check it from a normal PowerShell window:

```powershell
powershell -ExecutionPolicy Bypass -File .\quiet-admin.ps1 verify
```

Go back (administrator window again):

```powershell
powershell -ExecutionPolicy Bypass -File .\quiet-admin.ps1 undo
```

`status` shows the setting and changes nothing. No restart is needed.

## How it works

One registry value decides: `ConsentPromptBehaviorAdmin` in `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System`. The default is 5. [Microsoft calls 0](https://learn.microsoft.com/windows/security/application-security/application-control/user-account-control/settings-and-configuration) "Elevate without prompting". The dimmed screen belongs to the question, so both go together.

User Account Control itself stays on (`EnableLUA` = 1): programs still start without administrator rights and have to request them. Turning it off entirely is a different, bigger change, and this tool never does it.

## What it guarantees

Write the settings as s = (c, d, u): `ConsentPromptBehaviorAdmin`, `PromptOnSecureDesktop`, `EnableLUA`. For every s with u = 1:

1. apply(s) = (0, d, u): only c changes.
2. apply(apply(s)) = apply(s): running it twice is safe.
3. undo(apply(s)) = s: the old value comes back, even if it was not set at all.
4. `verify` answers "no prompt" only after three real administrator launches each got their rights within half a second of a normal launch, too fast for anyone to answer a question. A registry value alone is not taken as proof.

`test.ps1` checks 1 to 3 from all 14 starting states. It uses a throwaway key; GitHub Actions also runs it on the real setting of a disposable Windows computer.

`verify` ends with 0 for no prompt, 1 for prompts, 2 for cannot tell (for example on a very busy computer).

## Limits

- It is for accounts in the Administrators group. Standard accounts are still asked for a password.
- On a work or school computer, the organization's policy can set the value back.
- Windows 11's optional "administrator protection" uses a different setting, so prompts stay there.

## License

MIT
