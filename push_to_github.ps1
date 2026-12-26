param(
    [Parameter(Mandatory=$true)]
    [string]$RepoUrl
)

$ErrorActionPreference = "Stop"
Write-Host "=== رفع تطبيق ابن المختار POS للجوال إلى GitHub ===" -ForegroundColor Cyan

if (-not (Test-Path ".git")) {
    git init
    git branch -M main
}

git add .
git commit -m "Release v2.0.0: Full Native Flutter Mobile POS & Driver Suite" 2>$null
if ($LASTEXITCODE -ne 0) {
    Write-Host "لا توجد تغييرات جديدة للحفظ، جاري الرفع..." -ForegroundColor Yellow
}

$remotes = git remote
if ($remotes -contains "origin") {
    git remote set-url origin $RepoUrl
} else {
    git remote add origin $RepoUrl
}

git push -u origin main --force
Write-Host "تم الرفع بنجاح! افتح تبويب Actions في GitHub لتحميل ملف APK الجاهز." -ForegroundColor Green
