# Check current Git branch
$currentBranch = git branch --show-current

if ([string]::IsNullOrEmpty($currentBranch)) {
    Write-Host "Không tìm thấy nhánh Git hiện tại. Hãy chắc chắn rằng bạn đang ở trong thư mục dự án Git." -ForegroundColor Red
    exit 1
}

Write-Host "Nhánh hiện tại của bạn là: " -NoNewline
Write-Host "$currentBranch" -ForegroundColor Green

# Check git status for uncommitted changes
$status = git status --porcelain
if ($status) {
    Write-Host "`n[CẢNH BÁO] Bạn đang có các thay đổi chưa được commit:" -ForegroundColor Yellow
    Write-Host $status
    Write-Host "Việc pull code có thể gây ra xung đột (conflict). Bạn có muốn tiếp tục không? (Y/N)" -NoNewline
    $confirmation = Read-Host
    if ($confirmation -ne "Y" -and $confirmation -ne "y") {
        Write-Host "Đã hủy thao tác pull code." -ForegroundColor Yellow
        exit 0
    }
}

# Pulling code
Write-Host "`nĐang kéo code mới nhất từ remote (origin/$currentBranch)..." -ForegroundColor Cyan
git pull origin $currentBranch

if ($LASTEXITCODE -eq 0) {
    Write-Host "Cập nhật code thành công!" -ForegroundColor Green
} else {
    Write-Host "Có lỗi xảy ra trong quá trình pull code. Vui lòng kiểm tra lại." -ForegroundColor Red
}
