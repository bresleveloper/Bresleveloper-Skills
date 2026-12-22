# One headless job for nemotron-3-super:cloud through pi. The Windows user name, profile folder name
# and computer name are scrubbed from everything pi sends (nemo-scrub.ts). Prints the final answer.
#
#   & <this folder>\nemo.ps1 prompt.txt                                      (no tools)
#   & <this folder>\nemo.ps1 prompt.txt -Tools read -Dir src -Attach notes.txt,data.csv
#
# No sandbox: -Tools limits which tools the model gets, not which folders they reach.
param(
  [Parameter(Mandatory)][string]$Prompt,
  [string[]]$Attach = @(),
  [string]$Dir = '.',
  [ValidateSet('none', 'read', 'write')][string]$Tools = 'none'
)
$ErrorActionPreference = 'Stop'

$scrub = Join-Path $PSScriptRoot 'nemo-scrub.ts'
if (-not (Test-Path -LiteralPath $scrub -PathType Leaf)) { throw "nemo: $scrub is missing; nothing was sent" }

$toolArgs = @(switch ($Tools) {
  'none'  { '--no-tools' }
  'read'  { '--tools', 'read,grep,find,ls' }
  'write' { '--tools', 'read,grep,find,ls,edit,write,bash' }
})

# Attachments travel on stdin with the prompt: pi.cmd mangles %VAR%, & and newlines in arguments.
$root = (Resolve-Path -LiteralPath $Dir).ProviderPath
$prefix = $root.TrimEnd('\') + '\'
$text = ''
foreach ($file in $Attach) {
  $full = (Resolve-Path -LiteralPath $file).ProviderPath
  $shown = if ($full.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) { $full.Substring($prefix.Length) } else { Split-Path $full -Leaf }
  $text += "<file name=`"$shown`">`n$([IO.File]::ReadAllText($full))`n</file>`n"
}
$text += [IO.File]::ReadAllText((Resolve-Path -LiteralPath $Prompt).ProviderPath)

$oldEncoding = [Console]::OutputEncoding
Push-Location -LiteralPath $root
try {
  $OutputEncoding = [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
  $ErrorActionPreference = 'Continue'   # pi writing to stderr must not abort the script
  $text | ollama launch pi --model nemotron-3-super:cloud -- -p --no-session --no-context-files --no-skills --no-prompt-templates --no-mcp @toolArgs -e $scrub
} finally {
  [Console]::OutputEncoding = $oldEncoding
  Pop-Location
}
exit $LASTEXITCODE
