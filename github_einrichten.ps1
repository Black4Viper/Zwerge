$ErrorActionPreference = "Stop"
gh auth status
if ($LASTEXITCODE -ne 0) { Write-Host "Bitte zuerst: gh auth login"; exit 1 }

if (-not (Test-Path .git)) { git init -b main }
git add .
git commit -m "Zwerge: Voxelwelt und steuerbare Zwerge"
gh repo create Zwerge --private --source . --push
if ($LASTEXITCODE -ne 0) { Write-Host "Repository konnte nicht angelegt werden."; exit 1 }

function Meilenstein($titel, $status, $aufgaben) {
    gh api "repos/{owner}/{repo}/milestones" -f "title=$titel" -f "state=$status" | Out-Null
    foreach ($a in $aufgaben) { gh issue create --title $a --body "Meilenstein: $titel" --milestone $titel }
}

Meilenstein "1. Grabbare Voxelwelt" "closed" @()
Meilenstein "2. Zwerge steuern" "open" @("Steuerung und Aussehen unter Windows testen")
Meilenstein "3. Rohstoffe und Lager" "open" @("Gegrabene Felder lassen Rohstoffe fallen", "Zwerge tragen Rohstoffe ins Lager")
Meilenstein "4. Bedürfnisse" "open" @("Hunger und Schlaf")
Meilenstein "5. Gebäude und Produktion" "open" @("Erste Werkstatt")

gh repo view --web
