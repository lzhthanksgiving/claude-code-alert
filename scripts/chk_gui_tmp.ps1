$ErrorActionPreference = 'Stop'
$src = Get-Content -Raw -Path $args[0]
$tokens = $null; $errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$tokens, [ref]$errors)
if ($errors.Count -eq 0) {
    Add-Content -Path "$env:TEMP\gui_syntax_result.txt" -Value 'PS_SYNTAX_OK' -Force
} else {
    Add-Content -Path "$env:TEMP\gui_syntax_result.txt" -Value ('PS_ERRORS_' + $errors.Count) -Force
}
