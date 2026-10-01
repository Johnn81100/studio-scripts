# part-modeles.ps1 : part de chaque modele (Opus, Sonnet, Haiku) dans l'usage Claude Code
# Usage : powershell -ExecutionPolicy Bypass -File part-modeles.ps1 [-Depuis 20260929]
param([string]$Depuis = "20260929")

$json = (npx ccusage@latest daily --since $Depuis --json) -join "`n"
$d = $json | ConvertFrom-Json

$lignes = $d.daily.modelBreakdowns | Group-Object { ($_.modelName -replace '^claude-', '') -replace '-\d.*$', '' } | ForEach-Object {
    $g = $_.Group
    $tokens = ($g | Measure-Object -Sum -Property inputTokens, outputTokens, cacheCreationTokens, cacheReadTokens | Measure-Object -Sum -Property Sum).Sum
    $cout = ($g | Measure-Object -Sum -Property cost).Sum
    $sansPrix = @($g | Where-Object { $_.missingPricing }).Count -gt 0
    [pscustomobject]@{ Modele = $_.Name; Tokens = $tokens; Cout = [math]::Round($cout, 2); PrixManquant = $sansPrix }
}

$total = ($lignes | Measure-Object -Sum -Property Tokens).Sum
if (-not $total) { Write-Host "Aucune donnee depuis $Depuis."; exit 0 }

Write-Host "Usage Claude Code depuis $Depuis"
$lignes | Sort-Object Tokens -Descending |
    Select-Object Modele, @{n = 'Tokens'; e = { '{0:N0}' -f $_.Tokens } }, @{n = 'Part'; e = { '{0:P0}' -f ($_.Tokens / $total) } }, @{n = 'Cout ($)'; e = { $_.Cout } }, PrixManquant |
    Format-Table -AutoSize

if ($lignes | Where-Object { $_.PrixManquant }) {
    Write-Host "PrixManquant = True : ccusage ne connait pas encore le prix de ce modele, son cout est sous-estime (Sonnet 5.5 : 2 $ / 10 $ par million)."
}
