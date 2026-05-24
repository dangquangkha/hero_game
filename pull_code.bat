@echo off
chcp 65001 > nul
echo ======================================================
echo    HỆ THỐNG TỰ ĐỘNG KIỂM TRA ^& PULL CODE (GIT)
echo ======================================================

:: Check if git is installed
where git >nul 2>nul
if %errorlevel% neq 0 (
    echo [LỖI] Git chưa được cài đặt hoặc chưa được thêm vào PATH!
    pause
    exit /b 1
)

:: Get current branch
for /f "tokens=*" %%i in ('git branch --show-current 2^>nul') do set CURRENT_BRANCH=%%i

if "%CURRENT_BRANCH%"=="" (
    echo [LỖI] Không tìm thấy nhánh Git. Bạn có đang ở trong thư mục dự án Git không?
    pause
    exit /b 1
)

echo Nhánh hiện tại của bạn là: %CURRENT_BRANCH%
echo.

:: Check for uncommitted changes
git status --porcelain | findstr /R "^" >nul
if %errorlevel% eq 0 (
    echo [CẢNH BÁO] Bạn đang có các thay đổi chưa được commit:
    git status --short
    echo.
    echo Việc pull code có thể gây ra xung đột (conflict).
    set /p confirm="Bạn vẫn muốn tiếp tục pull? (Y/N): "
    if /i not "%confirm%"=="Y" (
        echo Đã hủy thao tác pull code.
        pause
        exit /b 0
    )
)

:: Pull code
echo Đang kéo code mới nhất từ remote (origin/%CURRENT_BRANCH%)...
git pull origin %CURRENT_BRANCH%

if %errorlevel% eq 0 (
    echo.
    echo Cập nhật code thành công!
) else (
    echo.
    echo [LỖI] Có lỗi xảy ra khi pull code. Vui lòng kiểm tra lại.
)

pause
